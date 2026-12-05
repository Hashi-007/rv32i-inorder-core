# Five-Stage RV32I Core

Designed by **Muhammad Hashir Aslam**.

A synthesizable, single-issue, in-order RV32I processor written in SystemVerilog. The core has separate instruction and data memory ports and exposes instruction retirement and fault information for verification.

## Microarchitecture

```text
Fetch → IF/ID → Decode → ID/EX → Execute → EX/MEM → Memory → MEM/WB → Writeback
```

- Fetch tracks an outstanding instruction request, holds a spare response, and discards stale responses after a redirect.
- Decode reads two operands. Execute forwards results from EX/MEM and writeback, handles dependent-load stalls with the core control, and resolves branches and jumps.
- The memory stage supports byte, halfword, and word accesses with store strobes and signed or unsigned load formatting. A terminal fault halts the core and reports its PC, cause, and value.
- The register file uses distributed RAM with one resettable written bit per writable register. IF/ID write-enable logic uses Decode eligibility and instruction-response availability directly.

The synthesis top is [rv32i_core](rtl/rv32i_core.sv). The [simulation RAM](sim/shared_ram.sv) services both memory ports in the testbench.

## Verification

| Check | Recorded result |
| --- | --- |
| Spike differential stress | 16 programs, 1,103,825 instruction retirements, and 320,033 data transfers checked |
| RISC-V ACT4 base-I | 39 of 39 programs passed with Spike-generated signatures and 256 KiB simulation RAM |
| Fetch request hold | Both assertions proved with SymbiYosys and Z3 |
| Register file reset | Cold and repeated reset, both read ports, and `x0` checked in Questa |

The Spike regression compares retirement and data-transfer traces. It exercises forwarding, branches, subword accesses, and independent memory wait states. [Recorded regression results](docs/verification_results.txt)

The ACT4 run used the [RISC-V architectural test suite](https://github.com/riscv/riscv-arch-test/tree/8885b81f0ec407feed6e17ec17da5f8728429357). The smoke and stress commands below generate reference traces with Unicorn.

### Run the simulations

From the repository root in PowerShell, with Questa `vsim` on your path, set up the Python dependency once and run the supplied images or stress programs.

```powershell
python -m venv sim/.venv
& ./sim/.venv/Scripts/python.exe -m pip install -r sim/requirements.txt
vsim -c -do "do sim/run.do all"
vsim -c -do "do sim/run.do stress"
```

For a Spike comparison on a supplied image, convert a Spike commit log to the testbench's reference format and pass that trace to the simulator. The ELF run in Spike and the RTL hex image must represent the same program.

```powershell
& ./sim/.venv/Scripts/python.exe sim/spike_reference.py sim/load_store.hex spike.log work/load_store.spike.reference
vsim -c -do "do sim/run.do load_store work/load_store.spike.reference"
```

For the Fetch proof, run `sby fetch_hold.sby` from the `formal` directory with SymbiYosys, Yosys, and Z3 available.

## FPGA implementation

Vivado 2019.1 placed and routed the core out of context on an Artix-7 `xc7a35tcpg236-1` with a 100 MHz clock constraint. The reports cover internal core timing.

| Post-route metric | Result |
| --- | ---: |
| Slice LUTs | 1,868 |
| Flip-flops | 938 |
| LUTs used as memory, included above | 48 |
| Worst setup slack at 100 MHz | −2.995 ns |
| Estimated internal clock limit from setup slack | 77.0 MHz |

Vivado routed the design with zero routing errors. The limiting path runs from EX/MEM valid to the active instruction address register in Fetch.

Run the same flow from a Vivado-compatible checkout path.

```powershell
vivado -mode batch -source fpga/run_ooc.tcl -nojournal -nolog
```

The reports and routed checkpoint are written to `build/vivado/`.
