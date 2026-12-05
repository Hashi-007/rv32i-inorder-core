# Five-Stage RV32I Core

A single-issue, in-order RISC-V processor written in SystemVerilog. It has separate instruction and data memory interfaces and exposes a retirement trace for differential verification. [Core RTL](rtl/rv32i_core.sv)

## Pipeline

```mermaid
flowchart LR
    fetch[Fetch] -->|IF/ID| decode[Decode]
    decode -->|ID/EX| execute[Execute]
    execute -->|EX/MEM| memory[Memory]
    memory -->|MEM/WB| writeback[Writeback]
```

- Fetch buffers a spare instruction and drops stale memory responses after a redirect.
- Execute resolves branches and jumps and forwards operands from EX/MEM and writeback. The pipeline stalls dependent instructions until a load result is available.
- The memory interface supports byte, halfword, and word accesses. A terminal fault halts the core and reports the faulting PC, cause, and value.

## Verification

| Check | Result |
| --- | --- |
| RV32I architectural tests | **39/39** ACT4 base-I programs passed with Spike-generated signatures |
| Spike differential stress | **16 programs** matched across **1,103,825** instruction retirements and **320,033** data transfers |
| Fetch request stability | SymbiYosys proved that a pending request keeps valid asserted and the address stable |
| Register file | Both read ports, `x0`, and repeated reset checked in Questa |

[Regression results](docs/verification_results.txt) · [ACT4 revision](https://github.com/riscv/riscv-arch-test/tree/8885b81f0ec407feed6e17ec17da5f8728429357)

## Artix-7 implementation

Vivado 2019.1, `xc7a35tcpg236-1`, core-only place and route. The register file maps to LUTRAM, and the IF/ID write enable has a shorter control path.

| Post-route resource | First build | Current build |
| --- | ---: | ---: |
| Slice LUTs | 2,430 | **1,868** |
| Flip-flops | 1,909 | **938** |

The current build uses 48 of its LUTs as RAM. At the 100 MHz constraint, worst setup slack was **−2.995 ns**, which gives an estimated internal clock limit of **77.0 MHz**.

## Run the project

Run the examples and stress tests from the repository root with Python and Questa on your path. This flow uses Unicorn to generate the reference traces.

```powershell
python -m venv sim/.venv
& ./sim/.venv/Scripts/python.exe -m pip install -r sim/requirements.txt
vsim -c -do "do sim/run.do all"
vsim -c -do "do sim/run.do stress"
```

For a custom Spike comparison, convert the Spike commit log to the testbench's reference format. [Trace converter](sim/spike_reference.py)

For the Fetch proof, run `sby fetch_hold.sby` from `formal/` with SymbiYosys, Yosys, and Z3.

```powershell
vivado -mode batch -source fpga/run_ooc.tcl -nojournal -nolog
```

Vivado writes its reports and checkpoint to `build/vivado/`.
