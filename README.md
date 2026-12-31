# RISC-V reorder buffer in Verilog

An instruction can finish before an older one. When is it allowed to update the register file?

This standalone RTL example isolates the retirement logic from my out-of-order RISC-V project. It accepts one destination per cycle, captures 32-bit results by tag and retires the oldest completed entry first. The [project overview](https://saicharan-silicon-portfolio.github.io/#projects) covers the wider CPU design. This repository implements the reorder buffer only.

![x6 completes before x5. After a one-cycle stall the buffer retires x5 through x9 in order.](docs/retirement.svg)

Each column shows the signals just before a rising edge in the Icarus Verilog trace. The blue cells mark accepted results. Green cells mark transfers when both `retire_valid` and `retire_ready` are high. At step 5, the buffer ignores a second write to x5 and holds the first result.

## Datapath

```mermaid
flowchart LR
    I[Dispatch] -->|destination register| T[Tail allocation]
    T -->|slot tag| X[Execution units]
    T --> Q[Four entries]
    X -->|tag and result| Q
    Q --> H{Head complete?}
    H -->|yes| C[Retire when ready]
    H -->|no| W[Wait for completion]
    C -->|release slot| Q
```

## Run the checks

Use Icarus Verilog with SystemVerilog support. Run these commands from the repository root.

```sh
iverilog -g2012 -Wall -s reorder_buffer_tb -o sim.vvp rtl/reorder_buffer.v tb/reorder_buffer_tb.sv
vvp sim.vvp +trace
```

Open `rob.vcd` in GTKWave to inspect `issue_tag`, `wb_tag`, `retire_valid`, `retire_ready` and `retire_rd`. Omit `+trace` to skip waveform generation. To synthesize the design and run structural checks, use `yosys -s scripts/check.ys`.

## First five retirements

| Test step | Input or event | Retirement |
| --- | --- | --- |
| 1–2 | Allocate x5 and x6 in order | None |
| 3 | x6 completes with 22. Allocate x7. | None, x5 is pending |
| 4 | x5 completes with 11. Allocate x8. | None until the next edge |
| 5 | The consumer stalls. A duplicate write to x5 is ignored. | None |
| 6 | x8 completes while the queue is full. | x5 = 11 |
| 7 | x7 completes. x9 reuses slot 0. | x6 = 22 |
| 8–10 | x9 completes, then the queue drains. | x7 = 33, x8 = 44, x9 = 55 |

## Verification results

The [testbench](tb/reorder_buffer_tb.sv) compares the [RTL](rtl/reorder_buffer.v) with an age-ordered reference queue on every step. It runs directed checks, a fixed 1,000-step stimulus sequence and a final drain. Icarus Verilog produced the following summary. The [Yosys script](scripts/check.ys) also passed its structural checks.

```text
PASS steps=1020 issued=215 retired=215
full_blocks=300 stalls=235 simultaneous=60 wraps=53
```

These are simulation counts. The test does not measure FPGA frequency or CPU throughput.

## What I learned

Completion and retirement need separate control signals. A ready bit lets later results wait without overwriting architectural state. The testbench also checks that a stalled head keeps its result while other slots complete.

## Interface limits

- A full queue accepts a new entry on the cycle after a slot is freed.
- The producer returns a tag after its allocation edge. Each completion belongs to the current occupant. The source must cancel stale responses across reset or slot reuse.
- The caller handles x0 suppression. Branch recovery, exceptions, register renaming and a complete instruction decoder are outside this example.
