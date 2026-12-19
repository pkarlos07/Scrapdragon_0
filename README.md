# Scrapdragon 0

Scrapdragon 0 is a superscalar, out-of-order RISC-V processor written in SystemVerilog for ECE 411 at the University of Illinois Urbana-Champaign. It was co-developed by Peter Karlos, Braden Miller, and Cole Loeblich.

## Supported ISA

The core targets **RV32IM**, the 32-bit RISC-V base integer instruction set (RV32I) with the M extension for integer multiplication, division, and remainder.

## Microarchitecture

- Dual-instruction fetch, decode, and dispatch
- Gshare branch prediction and pipeline recovery on mispredictions
- Register renaming with a physical register file
- Reservation stations for out-of-order issue to integer, multiply, divide, and memory units
- Reorder buffer for in-order retirement
- Load/store queue with a post-commit store buffer and store-to-load forwarding
- Separate instruction and data caches with pseudo-LRU replacement and a shared memory arbiter

## Running a simulation

From the repository root, run the IPC test in the ECE 411 environment with SCons, Synopsys VCS, and the RISC-V toolchain configured.

```bash
cd mp_ooo
scons sim PROG=tests/ipc.s
```

To run another test, set `PROG` to its path relative to `mp_ooo`. Check `build/sim/vcs/top_tb/simulation.log` for simulation output and any mismatches against the Spike reference model.
