"""Generate a Unicorn trace for an aligned RV32I program ending in ECALL or EBREAK."""

import argparse
from pathlib import Path
import re

from unicorn import (
    UC_ARCH_RISCV,
    UC_HOOK_CODE,
    UC_HOOK_MEM_READ,
    UC_HOOK_MEM_WRITE,
    UC_MEM_WRITE,
    UC_MODE_RISCV32,
    Uc,
    UcError,
)
from unicorn.riscv_const import UC_RISCV_REG_PC, UC_RISCV_REG_X0


RAM_BYTES = 64 * 1024
TERMINAL_TRAPS = {0x00000073: 11, 0x00100073: 3}
MAX_INSTRUCTIONS = 200_000

# Loads, ALU instructions, LUI, AUIPC, and jumps have a destination register.
REGISTER_WRITE_OPCODES = {0x03, 0x13, 0x17, 0x33, 0x37, 0x67, 0x6F}
RV32I_OPCODES = REGISTER_WRITE_OPCODES | {0x0F, 0x23, 0x63}


def load_memory(image_path, ram_bytes=RAM_BYTES):
    """Load the same word-addressed hex image as the RTL testbench."""
    memory = bytearray(ram_bytes)
    contents = re.sub(
        r"/\*.*?\*/|//[^\n]*", " ", image_path.read_text(encoding="ascii"), flags=re.S
    )
    word_index = 0
    for token in contents.split():
        if token.startswith("@"):
            word_index = int(token[1:], 16)
            continue

        byte_address = word_index * 4
        word = int(token, 16)
        if not 0 <= byte_address <= ram_bytes - 4 or not 0 <= word <= 0xFFFFFFFF:
            raise ValueError(f"Invalid RAM word {token} at index 0x{word_index:x}")
        memory[byte_address:byte_address + 4] = word.to_bytes(4, "little")
        word_index += 1

    return memory


def reference_trace(memory):
    cpu = Uc(UC_ARCH_RISCV, UC_MODE_RISCV32)
    cpu.mem_map(0, RAM_BYTES)
    cpu.mem_write(0, bytes(memory))
    cpu.reg_write(UC_RISCV_REG_PC, 0)
    records = []
    previous = None
    finished = False

    def record_data_transfer(engine, access, address, size, value, _):
        if size not in (1, 2, 4) or address % size:
            raise ValueError(f"Expected an aligned RV32I access at 0x{address:08x}")

        word_address = address & ~3
        byte_offset = address & 3
        if access == UC_MEM_WRITE:
            strobe = ((1 << size) - 1) << byte_offset
            data = (value & ((1 << (8 * size)) - 1)) << (8 * byte_offset)
        else:
            strobe = 0
            data = int.from_bytes(engine.mem_read(word_address, 4), "little")

        records.append(f"MEM {word_address:08x} {strobe:x} {data:08x}")

    def begin_instruction(engine, pc, size, _):
        nonlocal previous, finished
        # The next instruction's hook sees the previous instruction's result.
        if previous is not None:
            retired_pc, retired_instruction, rd = previous
            result = engine.reg_read(UC_RISCV_REG_X0 + rd) & 0xFFFFFFFF
            records.append(
                f"RETIRE {retired_pc:08x} {retired_instruction:08x} "
                f"{int(rd != 0)} {rd:02x} {result:08x}"
            )

        if size != 4 or pc % 4 or not 0 <= pc <= RAM_BYTES - 4:
            raise ValueError(f"Invalid RV32I instruction address 0x{pc:08x}")

        instruction = int.from_bytes(engine.mem_read(pc, 4), "little")
        if instruction in TERMINAL_TRAPS:
            records.append(f"TRAP {TERMINAL_TRAPS[instruction]:x} {pc:08x}")
            finished = True
            engine.emu_stop()
            return

        opcode = instruction & 0x7F
        if opcode not in RV32I_OPCODES:
            raise ValueError(f"Unsupported instruction 0x{instruction:08x} at PC 0x{pc:08x}")

        rd = (instruction >> 7) & 0x1F if opcode in REGISTER_WRITE_OPCODES else 0
        previous = (pc, instruction, rd)

    cpu.hook_add(UC_HOOK_MEM_READ | UC_HOOK_MEM_WRITE, record_data_transfer)
    cpu.hook_add(UC_HOOK_CODE, begin_instruction)
    cpu.emu_start(0, RAM_BYTES, count=MAX_INSTRUCTIONS + 1)
    if not finished:
        raise ValueError(f"Reference stopped without ECALL or EBREAK within {MAX_INSTRUCTIONS} instructions")
    return records


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()

    try:
        records = reference_trace(load_memory(args.image))
        args.output.write_text("\n".join(records) + "\n", encoding="ascii")
    except (OSError, ValueError, UcError) as error:
        parser.exit(1, f"Reference error for {args.image.name}: {error}\n")

    print(f"Generated reference trace for {args.image.stem}")


if __name__ == "__main__":
    main()
