"""Generate repeatable RV32I stress programs and their Unicorn traces."""

import argparse
from collections import Counter
from pathlib import Path
import random

from reference import RAM_BYTES, load_memory, reference_trace


BLOCKS = 1024
LOOP_REPEATS = 16
DATA_BASE = 0xE000
DATA_START = DATA_BASE - 2048
JUMP_BASE, POSITIVE, NEGATIVE, LOOP_COUNT, DATA_REG = range(27, 32)

# The field values follow riscv-opcodes' rv_i and rv32_i definitions.
REGISTER_ALU = {
    "add": (0, 0), "sub": (0, 32), "sll": (1, 0), "slt": (2, 0), "sltu": (3, 0),
    "xor": (4, 0), "srl": (5, 0), "sra": (5, 32), "or": (6, 0), "and": (7, 0),
}
IMMEDIATE_ALU = {"addi": 0, "slti": 2, "sltiu": 3, "xori": 4, "ori": 6, "andi": 7}
SHIFT_IMMEDIATE = {"slli": (1, 0), "srli": (5, 0), "srai": (5, 32)}
LOADS = {"lb": (0, 1), "lh": (1, 2), "lw": (2, 4), "lbu": (4, 1), "lhu": (5, 2)}
STORES = {"sb": (0, 1), "sh": (1, 2), "sw": (2, 4)}
BRANCHES = {
    "beq": (0, (0, 0), (0, POSITIVE)),
    "bne": (1, (0, POSITIVE), (0, 0)),
    "blt": (4, (NEGATIVE, POSITIVE), (POSITIVE, NEGATIVE)),
    "bge": (5, (POSITIVE, NEGATIVE), (NEGATIVE, POSITIVE)),
    "bltu": (6, (POSITIVE, NEGATIVE), (NEGATIVE, POSITIVE)),
    "bgeu": (7, (NEGATIVE, POSITIVE), (POSITIVE, NEGATIVE)),
}
ALU_NAMES = tuple(REGISTER_ALU) + tuple(IMMEDIATE_ALU) + tuple(SHIFT_IMMEDIATE)
MNEMONICS = set(ALU_NAMES) | set(LOADS) | set(STORES) | set(BRANCHES) | {
    "lui", "auipc", "jal", "jalr", "fence", "ecall", "ebreak",
}
EDGE_VALUES = (0, 1, -1, 0x7FFFFFFF, 0x80000000, 0xAAAAAAAA, 0x55555555)
EDGE_IMMEDIATES = (-2048, -1, 0, 1, 2047)


def i_word(opcode, funct3, rd, rs1, immediate):
    return ((immediate & 0xFFF) << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | opcode


def branch_word(funct3, rs1, rs2, offset):
    offset &= 0x1FFF
    return (
        ((offset >> 12) << 31) | (((offset >> 5) & 0x3F) << 25) |
        (rs2 << 20) | (rs1 << 15) | (funct3 << 12) |
        (((offset >> 1) & 0xF) << 8) | (((offset >> 11) & 1) << 7) | 0x63
    )


def jump_word(rd, offset):
    offset &= 0x1FFFFF
    return (
        ((offset >> 20) << 31) | (((offset >> 1) & 0x3FF) << 21) |
        (((offset >> 11) & 1) << 20) | (((offset >> 12) & 0xFF) << 12) |
        (rd << 7) | 0x6F
    )


def generate_program(seed, image):
    rng = random.Random(seed)
    program = []
    latest_rd = 0

    def emit(name, word):
        program.append((name, word))

    def source():
        return rng.choice((latest_rd, rng.randrange(JUMP_BASE)))

    def arithmetic(name, rd, rs1):
        nonlocal latest_rd
        if name in REGISTER_ALU:
            funct3, funct7 = REGISTER_ALU[name]
            word = (funct7 << 25) | (source() << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | 0x33
        elif name in SHIFT_IMMEDIATE:
            funct3, funct7 = SHIFT_IMMEDIATE[name]
            shift = rng.choice((0, 1, 31, rng.randrange(32)))
            word = i_word(0x13, funct3, rd, rs1, (funct7 << 5) | shift)
        else:
            immediate = rng.choice((*EDGE_IMMEDIATES, rng.randrange(-2048, 2048)))
            word = i_word(0x13, IMMEDIATE_ALU[name], rd, rs1, immediate)
        emit(name, word)
        latest_rd = rd

    def store(name, rs2, offset):
        funct3, _ = STORES[name]
        immediate = offset & 0xFFF
        emit(name, ((immediate >> 5) << 25) | (rs2 << 20) | (DATA_REG << 15) |
             (funct3 << 12) | ((immediate & 0x1F) << 7) | 0x23)

    def load_use(name, offset):
        rd = rng.randrange(1, JUMP_BASE)
        emit(name, i_word(0x03, LOADS[name][0], rd, DATA_REG, offset))
        arithmetic("addi", rng.randrange(1, JUMP_BASE), rd)

    def memory_sequence(fence=False):
        store_name = rng.choice(tuple(STORES))
        _, width = STORES[store_name]
        offset = rng.randrange(-2048, 2048, width)
        load_name = rng.choice([name for name, (_, size) in LOADS.items() if size == width])
        store(store_name, source(), offset)
        if fence:
            emit("fence", 0x0FF0000F)
        load_use(load_name, offset)
        store("sw", latest_rd, rng.randrange(-2048, 2048, 4))

    for rd in range(1, JUMP_BASE):
        value = EDGE_VALUES[rd - 1] if rd <= len(EDGE_VALUES) else rng.getrandbits(32)
        emit("lui", ((value + 0x800) & 0xFFFFF000) | (rd << 7) | 0x37)
        emit("addi", i_word(0x13, 0, rd, rd, value))
    emit("lui", DATA_BASE | (DATA_REG << 7) | 0x37)
    emit("addi", i_word(0x13, 0, POSITIVE, 0, 1))
    emit("addi", i_word(0x13, 0, NEGATIVE, 0, -1))
    emit("addi", i_word(0x13, 0, LOOP_COUNT, 0, LOOP_REPEATS))
    loop_pc = 4 * len(program)

    for name in ALU_NAMES:
        arithmetic(name, rng.randrange(1, JUMP_BASE), source())
    for name, (funct3, funct7) in SHIFT_IMMEDIATE.items():
        for shift in (0, 31):
            emit(name, i_word(0x13, funct3, 7, NEGATIVE, (funct7 << 5) | shift))
    for store_name, (_, width) in STORES.items():
        for lane in range(0, 4, width):
            offset = lane - 16
            store(store_name, NEGATIVE, offset)
            for load_name, (_, size) in LOADS.items():
                if size == width:
                    load_use(load_name, offset)
    for name, (funct3, taken, not_taken) in BRANCHES.items():
        for rs1, rs2 in (taken, not_taken):
            emit(name, branch_word(funct3, rs1, rs2, 8))
            store("sw", NEGATIVE, 0)
    emit("fence", 0x0FF0000F)

    for _ in range(BLOCKS):
        group = rng.randrange(8)
        if group < 2:
            for _ in range(4):
                arithmetic(rng.choice(ALU_NAMES), rng.randrange(JUMP_BASE), source())
        elif group < 4:
            memory_sequence()
        elif group == 4:
            arithmetic(rng.choice(ALU_NAMES), rng.randrange(1, JUMP_BASE), source())
            name = rng.choice(tuple(BRANCHES))
            emit(name, branch_word(BRANCHES[name][0], latest_rd, source(), 8))
            store("sw", latest_rd, 0)
            arithmetic(rng.choice(ALU_NAMES), rng.randrange(JUMP_BASE), source())
        elif group == 5:
            emit("jal", jump_word(rng.randrange(JUMP_BASE), 8))
            store("sw", source(), 0)
            emit("auipc", (JUMP_BASE << 7) | 0x17)
            rd = rng.randrange(1, JUMP_BASE)
            if rng.randrange(2):
                emit("jalr", i_word(0x67, 0, rd, JUMP_BASE, rng.choice((12, 13))))
            else:
                emit("addi", i_word(0x13, 0, JUMP_BASE, JUMP_BASE, 20))
                emit("jalr", i_word(0x67, 0, rd, JUMP_BASE, rng.choice((-4, -3))))
            store("sw", source(), 0)
            arithmetic("addi", rng.randrange(JUMP_BASE), rd)
        elif group == 6:
            rd = rng.randrange(1, JUMP_BASE)
            emit("lui", (rng.getrandbits(20) << 12) | (rd << 7) | 0x37)
            emit("auipc", (rng.getrandbits(20) << 12) | (rng.randrange(JUMP_BASE) << 7) | 0x17)
            arithmetic("addi", 0, rd)
            arithmetic("xor", rng.randrange(1, JUMP_BASE), 0)
        else:
            memory_sequence(fence=True)

    emit("addi", i_word(0x13, 0, LOOP_COUNT, LOOP_COUNT, -1))
    emit("beq", branch_word(0, LOOP_COUNT, 0, 8))
    emit("jal", jump_word(0, loop_pc - 4 * len(program)))
    if seed % 4 >= 2:
        emit("ecall", 0x00000073)
    else:
        emit("ebreak", 0x00100073)

    if 4 * len(program) > DATA_START or DATA_START + 4096 > RAM_BYTES:
        raise ValueError("Stress program and data must fit in the shared RAM")
    with image.open("w", encoding="ascii") as stream:
        stream.writelines(f"{word:08x}\n" for _, word in program)
        stream.write(f"@{DATA_START // 4:x}\n")
        stream.writelines(f"{rng.getrandbits(32):08x}\n" for _ in range(1024))
    return program


def record_coverage(program, trace, counts, branches, store_masks):
    retired = 0
    transfers = 0
    locations = set()
    previous_name, previous_pc = "", 0
    for record in trace:
        kind, *fields = record.split()
        if kind == "MEM":
            transfers += 1
            mask = int(fields[1], 16)
            if mask:
                store_masks[mask] += 1
            continue

        pc = int(fields[0 if kind == "RETIRE" else 1], 16)
        name, word = program[pc // 4]
        if kind == "RETIRE":
            if word != int(fields[1], 16):
                raise ValueError(f"Unexpected executable memory change at PC 0x{pc:08x}")
            retired += 1
            locations.add(pc)
        counts[name] += 1
        if previous_name in BRANCHES:
            branches[previous_name, pc != previous_pc + 4] += 1
        previous_name, previous_pc = name, pc
    return retired, transfers, len(locations)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("first_seed", type=int)
    parser.add_argument("seed_count", type=int)
    args = parser.parse_args()
    last_seed = args.first_seed + args.seed_count - 1
    if args.first_seed < 1 or args.seed_count < 1 or last_seed > 0xFFFFFFFF:
        parser.error("Choose a positive seed and count within the 32-bit seed range")

    args.directory.mkdir(parents=True, exist_ok=True)
    counts, branches, store_masks = Counter(), Counter(), Counter()
    results = []
    for seed in range(args.first_seed, last_seed + 1):
        image = args.directory / f"seed_{seed}.hex"
        program = generate_program(seed, image)
        trace = reference_trace(load_memory(image))
        image.with_suffix(".reference").write_text("\n".join(trace) + "\n", encoding="ascii")
        retired, transfers, locations = record_coverage(program, trace, counts, branches, store_masks)
        results.append((seed, retired, transfers, locations))

    (args.directory / "programs.txt").write_text(
        "".join((args.directory / f"seed_{seed}.hex").as_posix() + "\n" for seed, *_ in results),
        encoding="ascii",
    )

    with (args.directory / "coverage.txt").open("w", encoding="ascii") as report:
        report.write("Unicorn instruction coverage for the selected stress programs\n\n")
        report.write(f"RV32I mnemonics exercised  {len(counts)}/{len(MNEMONICS)}\n")
        report.write(f"Distinct executed instruction locations across seeds  {sum(row[3] for row in results):,}\n\n")
        report.write("Seed        Retirements    Data transfers    Instruction locations\n")
        for seed, retired, transfers, locations in results:
            report.write(f"{seed:<12}{retired:>11,}{transfers:>18,}{locations:>25,}\n")
        report.write("\nInstruction   Executions\n")
        for name in sorted(MNEMONICS):
            report.write(f"{name:<12}{counts[name]:>12,}\n")
        report.write("\nBranch          Taken    Not taken\n")
        for name in BRANCHES:
            report.write(f"{name:<12}{branches[name, True]:>9,}{branches[name, False]:>13,}\n")
        report.write("\nStore byte enables observed  ")
        report.write(" ".join(f"{mask:04b}" for mask in sorted(store_masks)) + "\n")

    print(f"Generated {len(results)} stress programs from seeds {args.first_seed} through {last_seed}")


if __name__ == "__main__":
    main()
