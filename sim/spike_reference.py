"""Convert a Spike RV32I commit log into the Questa checker's reference format."""

import argparse
from pathlib import Path
import re

from reference import REGISTER_WRITE_OPCODES, RV32I_OPCODES, TERMINAL_TRAPS, load_memory


COMMIT = re.compile(r"core\s+0:\s+3\s+0x([0-9a-f]{8})\s+\(0x([0-9a-f]{8})\)(.*)")
EFFECTS = re.compile(
    r"(?:\s+x\s*(\d{1,2})\s+0x([0-9a-f]{8}))?"
    r"(?:\s+mem\s+0x([0-9a-f]{8})(?:\s+0x([0-9a-f]{1,8}))?)?\s*"
)
TRAP = re.compile(r"core\s+0:\s+exception\s+(\w+),\s+epc\s+0x([0-9a-f]{8})")
TRAP_INSTRUCTIONS = {"trap_breakpoint": 0x00100073, "trap_machine_ecall": 0x00000073}
ACCESS_WIDTHS = {0x03: {0: 1, 1: 2, 2: 4, 4: 1, 5: 2}, 0x23: {0: 1, 1: 2, 2: 4}}


def memory_record(memory, instruction, address_hex, store_hex):
    opcode = instruction & 0x7F
    width = ACCESS_WIDTHS.get(opcode, {}).get((instruction >> 12) & 7)
    if address_hex is None or width is None or (store_hex is not None) != (opcode == 0x23):
        raise ValueError("memory effect does not match the instruction")

    address = int(address_hex, 16)
    if address % width or address + width > len(memory):
        raise ValueError(f"unaligned or out-of-range memory access at 0x{address:08x}")

    word_address = address & ~3
    lane = address & 3
    if store_hex is None:
        # Spike logs a load address. The RAM port returns the whole aligned word.
        strobe = 0
        data = int.from_bytes(memory[word_address:word_address + 4], "little")
    else:
        # Replay just the bytes from Spike's committed stores.
        value = int(store_hex, 16) & ((1 << (8 * width)) - 1)
        memory[address:address + width] = value.to_bytes(width, "little")
        strobe = ((1 << width) - 1) << lane
        data = value << (8 * lane)

    return f"MEM {word_address:08x} {strobe:x} {data:08x}"


def convert_trace(lines, memory):
    records = []
    for number, line in enumerate(lines, 1):
        line = line.strip()
        trap = TRAP.fullmatch(line)
        if trap:
            name, pc_hex = trap.groups()
            pc = int(pc_hex, 16)
            instruction = TRAP_INSTRUCTIONS.get(name)
            if (instruction is None or pc % 4 or pc + 4 > len(memory) or
                    int.from_bytes(memory[pc:pc + 4], "little") != instruction):
                raise ValueError(f"line {number}: unexpected {name} at 0x{pc:08x}")
            records.append(f"TRAP {TERMINAL_TRAPS[instruction]:x} {pc:08x}")
            return records

        commit = COMMIT.fullmatch(line)
        if commit is None:
            continue

        pc_hex, instruction_hex, changes = commit.groups()
        pc, instruction = int(pc_hex, 16), int(instruction_hex, 16)
        opcode = instruction & 0x7F
        if (opcode not in RV32I_OPCODES or pc % 4 or pc + 4 > len(memory) or
                int.from_bytes(memory[pc:pc + 4], "little") != instruction):
            raise ValueError(f"line {number}: unexpected instruction 0x{instruction:08x} at 0x{pc:08x}")

        effects = EFFECTS.fullmatch(changes)
        if effects is None:
            raise ValueError(f"line {number}: unrecognized Spike commit effects")
        rd_text, data_hex, address_hex, store_hex = effects.groups()
        rd = int(rd_text or "0")
        data = int(data_hex or "0", 16)
        expected_rd = (instruction >> 7) & 0x1F if opcode in REGISTER_WRITE_OPCODES else 0
        if rd != expected_rd:
            raise ValueError(f"line {number}: unexpected destination register x{rd}")

        if opcode in ACCESS_WIDTHS or address_hex is not None:
            try:
                records.append(memory_record(memory, instruction, address_hex, store_hex))
            except ValueError as error:
                raise ValueError(f"line {number}: {error}") from error

        records.append(f"RETIRE {pc:08x} {instruction:08x} {int(rd != 0)} {rd:02x} {data:08x}")

    raise ValueError("Spike log ended without an ECALL or EBREAK trap")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path, help="word-addressed hex image used by the RTL")
    parser.add_argument("log", type=Path, help="Spike log produced with -l --log-commits")
    parser.add_argument("output", type=Path, help="Questa reference trace to write")
    args = parser.parse_args()

    try:
        with args.log.open(encoding="ascii") as trace:
            records = convert_trace(trace, load_memory(args.image))
        args.output.write_text("\n".join(records) + "\n", encoding="ascii")
    except (OSError, ValueError) as error:
        parser.exit(1, f"Spike reference error for {args.image.name}: {error}\n")

    print(f"Generated Spike reference trace for {args.image.stem}")


if __name__ == "__main__":
    main()
