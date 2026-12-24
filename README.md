# RV32I 5-stage pipelined processor

SystemVerilog, IF - ID - EX - MEM - WB. Based on my single-cycle RV32I CPU.

- All RV32I base instructions. FENCE is a NOP, ECALL/EBREAK stop the core (`halted`).
- Forwarding from MEM and WB to EX
- Load-use: 1 cycle stall
- Taken branch / jump: resolved in EX, 2 cycle flush
- Instruction memory: 256 words, loaded from `rtl/programs.mem`
- Data memory: 256 words in block RAM

Not supported: CSRs, interrupts, traps, misaligned memory access.

## Simulation

    powershell -ExecutionPolicy Bypass -File scripts\run_sim.ps1

- `tb/instruction_tests_tb.sv` - test for each instruction
- `tb/pipelined_cpu_tb.sv` - hazard tests and random programs checked against a reference model

## Vivado

    vivado -mode batch -source scripts/create_project.tcl
    vivado -mode batch -source scripts/build.tcl

xc7z010clg400-1, 50 MHz, after routing: 1634 LUTs, 1377 registers, 0.5 BRAM, WNS 5.355 ns
(with `scripts/full_rom.mem` as the program). Add pin constraints before generating a bitstream.
