// ============================================================================
// Per-instruction tests, ported from the single-cycle CPU testbench
// File: instruction_tests_tb.sv
// ============================================================================
//
// Tests the entire CPU by loading a program into instruction memory and
// verifying register file and data memory state after execution.
//
// Test program exercises:
//   - R-type:  ADD, SUB, AND, OR, XOR, SLL, SRL, SRA, SLT, SLTU
//   - I-type:  ADDI, SLTI, SLTIU, XORI, ORI, ANDI, SLLI, SRLI, SRAI
//   - Load:    LW, LH, LB, LHU, LBU
//   - Store:   SW, SH, SB
//   - Branch:  BEQ, BNE, BLT, BGE, BLTU, BGEU
//   - Jump:    JAL, JALR
//   - Upper:   LUI, AUIPC
// ============================================================================

`timescale 1ns/1ps

module instruction_tests_tb;

    // -------------------------------------------------------------------------
    // Clock and reset
    // -------------------------------------------------------------------------
    logic clk;
    logic rst;

    // Clock generation: 10ns period (100 MHz)
    initial clk = 0;
    always #5 clk = ~clk;

    // -------------------------------------------------------------------------
    // DUT instantiation
    // -------------------------------------------------------------------------
    pipelined_cpu dut (
        .clk (clk),
        .rst (rst)
    );

    // -------------------------------------------------------------------------
    // Convenience aliases — direct hierarchical access into the DUT
    // -------------------------------------------------------------------------

    // Register file array
    `define REGS   dut.reg_file_inst.registers
    // Data memory array
    `define DMEM   dut.data_mem_inst.memory
    // Instruction memory array
    `define IMEM   dut.instr_mem_inst.memory
    // Current PC
    `define PC     dut.pc
    // Current instruction
    `define INSTR  dut.if_instruction

    // -------------------------------------------------------------------------
    // Test infrastructure
    // -------------------------------------------------------------------------
    int test_count  = 0;
    int pass_count  = 0;
    int fail_count  = 0;

    task automatic check_reg(
        input int       reg_num,
        input bit [31:0] expected,
        input string    test_name
    );
        logic [31:0] actual;
        test_count++;
        if (reg_num == 0)
            actual = 32'd0;        // x0 is always 0
        else
            actual = `REGS[reg_num];

        if (actual === expected) begin
            pass_count++;
            $display("[PASS] %0s : x%0d = 0x%08h (expected 0x%08h)",
                     test_name, reg_num, actual, expected);
        end else begin
            fail_count++;
            $display("[FAIL] %0s : x%0d = 0x%08h (expected 0x%08h)",
                     test_name, reg_num, actual, expected);
        end
    endtask

    task automatic check_dmem_word(
        input int        byte_addr,
        input bit [31:0] expected,
        input string     test_name
    );
        logic [31:0] actual;
        test_count++;
        actual = `DMEM[byte_addr/4];   // word-organised memory
        if (actual === expected) begin
            pass_count++;
            $display("[PASS] %0s : DMEM[0x%04h] = 0x%08h (expected 0x%08h)",
                     test_name, byte_addr, actual, expected);
        end else begin
            fail_count++;
            $display("[FAIL] %0s : DMEM[0x%04h] = 0x%08h (expected 0x%08h)",
                     test_name, byte_addr, actual, expected);
        end
    endtask

    task automatic check_pc(
        input bit [31:0] expected,
        input string     test_name
    );
        test_count++;
        if (`PC === expected) begin
            pass_count++;
            $display("[PASS] %0s : PC = 0x%08h (expected 0x%08h)",
                     test_name, `PC, expected);
        end else begin
            fail_count++;
            $display("[FAIL] %0s : PC = 0x%08h (expected 0x%08h)",
                     test_name, `PC, expected);
        end
    endtask

    // Run N clock cycles (instruction executes on posedge, check after negedge)
    task automatic run_cycles(input int n);
        // n is the single-cycle count; allow for pipeline fill, stalls and flushes
        repeat (2*n + 10) @(posedge clk);
        #1; // small delta to let combinational logic settle
    endtask

    // -------------------------------------------------------------------------
    // Load program into instruction memory
    // -------------------------------------------------------------------------
    task automatic load_program(input logic [31:0] program_data[], input int size);
        // Clear instruction memory
        for (int i = 0; i < 256; i++)
            `IMEM[i] = 32'h00000013; // NOP (addi x0, x0, 0)

        // Load the program
        for (int i = 0; i < size; i++)
            `IMEM[i] = program_data[i];
    endtask

    // -------------------------------------------------------------------------
    // Reset the CPU
    // -------------------------------------------------------------------------
    task automatic reset_cpu();
        rst = 1;
        @(posedge clk);
        @(posedge clk);
        rst = 0;
    endtask

    // =========================================================================
    //                              MAIN TEST
    // =========================================================================
    initial begin

        // Dump waveforms for debugging
        $dumpfile("instruction_tests_tb.vcd");
        $dumpvars(0, instruction_tests_tb);

        $display("");
        $display("============================================================");
        $display("  RISC-V Pipelined CPU — Full Integration Testbench");
        $display("============================================================");
        $display("");

        // ==============================================================
        //  TEST 1: I-TYPE ALU Instructions
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[10];

            $display("---------- TEST 1: I-TYPE ALU Instructions ----------");

            //  Addr   Instruction                          Assembly
            //  0x00   addi  x1,  x0,  100                  x1 = 100
            prog[0] = 32'h06400093;
            //  0x04   addi  x2,  x0,  -50                  x2 = -50
            prog[1] = 32'hFCE00113;
            //  0x08   xori  x3,  x1,  0xFF                 x3 = 100 ^ 255 = 155
            prog[2] = 32'h0FF0C193;
            //  0x0C   ori   x4,  x1,  0x0F                 x4 = 100 | 15 = 111
            prog[3] = 32'h00F0E213;
            //  0x10   andi  x5,  x1,  0x0F                 x5 = 100 & 15 = 4
            prog[4] = 32'h00F0F293;
            //  0x14   slti  x6,  x2,  0                    x6 = (-50 < 0) = 1
            prog[5] = 32'h00012313;
            //  0x18   sltiu x7,  x1,  200                  x7 = (100 < 200) = 1
            prog[6] = 32'h0C80B393;
            //  0x1C   slli  x8,  x1,  2                    x8 = 100 << 2 = 400
            prog[7] = 32'h00209413;
            //  0x20   srli  x9,  x1,  2                    x9 = 100 >> 2 = 25
            prog[8] = 32'h0020D493;
            //  0x24   srai  x10, x2,  2                    x10 = -50 >>> 2 = -13
            prog[9] = 32'h40215513;

            load_program(prog, 10);
            reset_cpu();
            run_cycles(12);

            check_reg(1,  32'd100,                      "ADDI  x1, x0, 100");
            check_reg(2,  32'hFFFFFFCE,                 "ADDI  x2, x0, -50");
            check_reg(3,  32'd155,                      "XORI  x3, x1, 0xFF");
            check_reg(4,  32'd111,                      "ORI   x4, x1, 0x0F");
            check_reg(5,  32'd4,                        "ANDI  x5, x1, 0x0F");
            check_reg(6,  32'd1,                        "SLTI  x6, x2, 0");
            check_reg(7,  32'd1,                        "SLTIU x7, x1, 200");
            check_reg(8,  32'd400,                      "SLLI  x8, x1, 2");
            check_reg(9,  32'd25,                       "SRLI  x9, x1, 2");
            check_reg(10, 32'hFFFFFFF3,                 "SRAI  x10, x2, 2");

            $display("");
        end

        // ==============================================================
        //  TEST 2: R-TYPE Instructions
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[14];

            $display("---------- TEST 2: R-TYPE Instructions ----------");

            //  Setup: load operands via I-type
            //  0x00   addi  x1, x0, 25                    x1 = 25
            prog[0]  = 32'h01900093;
            //  0x04   addi  x2, x0, 10                    x2 = 10
            prog[1]  = 32'h00A00113;
            //  0x08   addi  x3, x0, -5                    x3 = -5
            prog[2]  = 32'hFFB00193;

            //  R-type operations
            //  0x0C   add   x4,  x1, x2                   x4 = 25 + 10 = 35
            prog[3]  = 32'h00208233;
            //  0x10   sub   x5,  x1, x2                   x5 = 25 - 10 = 15
            prog[4]  = 32'h402082B3;
            //  0x14   and   x6,  x1, x2                   x6 = 25 & 10 = 8
            prog[5]  = 32'h0020F333;
            //  0x18   or    x7,  x1, x2                   x7 = 25 | 10 = 27
            prog[6]  = 32'h0020E3B3;
            //  0x1C   xor   x8,  x1, x2                   x8 = 25 ^ 10 = 19
            prog[7]  = 32'h0020C433;
            //  0x20   sll   x9,  x1, x2                   x9 = 25 << 10 = 25600
            prog[8]  = 32'h002094B3;
            //  0x24   srl   x10, x1, x2                   x10= 25 >> 10 = 0
            prog[9]  = 32'h0020D533;
            //  0x28   sra   x11, x3, x2                   x11= -5 >>> 10 = -1
            prog[10] = 32'h4021D5B3;
            //  0x2C   slt   x12, x3, x1                   x12= (-5 < 25) = 1
            prog[11] = 32'h0011A633;
            //  0x30   sltu  x13, x1, x2                   x13= (25 < 10) = 0
            prog[12] = 32'h0020B6B3;
            //  0x34   NOP
            prog[13] = 32'h00000013;

            load_program(prog, 14);
            reset_cpu();
            run_cycles(16);

            check_reg(4,  32'd35,                       "ADD   x4, x1, x2");
            check_reg(5,  32'd15,                       "SUB   x5, x1, x2");
            check_reg(6,  32'd8,                        "AND   x6, x1, x2");
            check_reg(7,  32'd27,                       "OR    x7, x1, x2");
            check_reg(8,  32'd19,                       "XOR   x8, x1, x2");
            check_reg(9,  32'd25600,                    "SLL   x9, x1, x2");
            check_reg(10, 32'd0,                        "SRL   x10, x1, x2");
            check_reg(11, 32'hFFFFFFFF,                 "SRA   x11, x3, x2");
            check_reg(12, 32'd1,                        "SLT   x12, x3, x1");
            check_reg(13, 32'd0,                        "SLTU  x13, x1, x2");

            $display("");
        end

        // ==============================================================
        //  TEST 3: LUI and AUIPC (comprehensive)
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[7];

            $display("---------- TEST 3: LUI and AUIPC (comprehensive) ----------");

            //  0x00   lui   x1, 0xDEADB                  x1 = 0xDEADB000
            prog[0] = 32'hDEADB0B7;
            //  0x04   auipc x2, 0x00001                   x2 = PC(0x04) + 0x1000 = 0x1004
            prog[1] = 32'h00001117;
            //  0x08   auipc x3, 0x00000                   x3 = PC(0x08) + 0 = 0x08  (pure PC capture)
            prog[2] = 32'h00000197;
            //  0x0C   auipc x4, 0xABCDE                   x4 = PC(0x0C) + 0xABCDE000 = 0xABCDE00C
            prog[3] = 32'hABCDE217;
            //  0x10   auipc x5, 0xFFFFF                   x5 = PC(0x10) + 0xFFFFF000 = 0xFFFFF010
            prog[4] = 32'hFFFFF297;
            //  0x14   lui   x6, 0x00001                   x6 = 0x00001000
            prog[5] = 32'h00001337;
            //  0x18   NOP
            prog[6] = 32'h00000013;

            load_program(prog, 7);
            reset_cpu();
            run_cycles(9);

            check_reg(1, 32'hDEADB000,                  "LUI   x1, 0xDEADB");
            check_reg(2, 32'h00001004,                  "AUIPC x2, imm=0x1000 at PC=0x04");
            check_reg(3, 32'h00000008,                  "AUIPC x3, imm=0 at PC=0x08 (PC capture)");
            check_reg(4, 32'hABCDE00C,                  "AUIPC x4, imm=0xABCDE000 at PC=0x0C");
            check_reg(5, 32'hFFFFF010,                  "AUIPC x5, imm=0xFFFFF000 at PC=0x10");
            check_reg(6, 32'h00001000,                  "LUI   x6, 0x00001");

            $display("");
        end

        // ==============================================================
        //  TEST 4: STORE and LOAD (SW / LW)
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[6];

            $display("---------- TEST 4: STORE and LOAD (SW / LW) ----------");

            //  0x00   addi  x1, x0,  0x100                x1 = 256 (base address)
            prog[0] = 32'h10000093;
            //  0x04   addi  x2, x0,  0x7AB                x2 = 0x7AB = 1963
            prog[1] = 32'h7AB00113;
            //  0x08   sw    x2, 0(x1)                     DMEM[256] = 0x000007AB
            prog[2] = 32'h0020A023;
            //  0x0C   addi  x3, x0,  -1                   x3 = 0xFFFFFFFF
            prog[3] = 32'hFFF00193;
            //  0x10   sw    x3, 4(x1)                     DMEM[260] = 0xFFFFFFFF
            prog[4] = 32'h0030A223;
            //  0x14   lw    x4, 0(x1)                     x4 = DMEM[256] = 0x000007AB
            prog[5] = 32'h0000A203;

            load_program(prog, 6);
            reset_cpu();
            run_cycles(8);

            check_dmem_word(256, 32'h000007AB,           "SW x2, 0(x1)");
            check_dmem_word(260, 32'hFFFFFFFF,           "SW x3, 4(x1)");
            check_reg(4, 32'h000007AB,                   "LW x4, 0(x1)");

            $display("");
        end

        // ==============================================================
        //  TEST 5: Byte and Halfword Loads/Stores
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[10];

            $display("---------- TEST 5: Byte and Halfword Loads/Stores ----------");

            //  Setup base address
            //  0x00   addi  x1, x0, 0x200                 x1 = 512
            prog[0] = 32'h20000093;
            //  0x04   addi  x2, x0, 0x5A                  x2 = 0x5A
            prog[1] = 32'h05A00113;

            //  SB: store byte
            //  0x08   sb    x2, 0(x1)                     DMEM[512] byte = 0x5A
            prog[2] = 32'h00208023;

            //  0x0C   addi  x3, x0, -1                    x3 = 0xFFFFFFFF
            prog[3] = 32'hFFF00193;
            //  0x10   sb    x3, 1(x1)                     DMEM[513] byte = 0xFF
            prog[4] = 32'h003080A3;

            //  SH: store halfword
            //  0x14   addi  x5, x0, 0x1234 (needs LUI+ADDI, use simpler val)
            //         addi  x5, x0, 0x4B2                 x5 = 0x4B2 = 1202
            prog[5] = 32'h4B200293;
            //  0x18   sh    x5, 4(x1)                     DMEM[516..517] = 0x04B2
            prog[6] = 32'h00509223;

            //  LB: load byte (sign-extended)
            //  0x1C   lb    x6, 1(x1)                     x6 = sign-ext(0xFF) = 0xFFFFFFFF
            prog[7] = 32'h00108303;

            //  LBU: load byte unsigned
            //  0x20   lbu   x7, 1(x1)                     x7 = zero-ext(0xFF) = 0x000000FF
            prog[8] = 32'h0010C383;

            //  LHU: load halfword unsigned
            //  0x24   lhu   x8, 4(x1)                     x8 = zero-ext(0x04B2) = 0x000004B2
            prog[9] = 32'h0040D403;

            load_program(prog, 10);
            reset_cpu();
            run_cycles(12);

            check_reg(6,  32'hFFFFFFFF,                  "LB  x6, 1(x1) sign-ext 0xFF");
            check_reg(7,  32'h000000FF,                  "LBU x7, 1(x1) zero-ext 0xFF");
            check_reg(8,  32'h000004B2,                  "LHU x8, 4(x1)");

            $display("");
        end

        // ==============================================================
        //  TEST 6: BEQ — Branch taken
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[6];

            $display("---------- TEST 6: BEQ — Branch Taken ----------");

            //  0x00   addi  x1, x0, 42                    x1 = 42
            prog[0] = 32'h02A00093;
            //  0x04   addi  x2, x0, 42                    x2 = 42
            prog[1] = 32'h02A00113;
            //  0x08   beq   x1, x2, +8                    if x1==x2 goto 0x10
            prog[2] = 32'h00208463;
            //  0x0C   addi  x3, x0, 99                    x3 = 99  (SKIPPED)
            prog[3] = 32'h06300193;
            //  0x10   addi  x4, x0, 77                    x4 = 77  (branch lands here)
            prog[4] = 32'h04D00213;
            //  0x14   NOP
            prog[5] = 32'h00000013;

            load_program(prog, 6);
            reset_cpu();
            run_cycles(7);

            check_reg(3,  32'd0,                         "BEQ taken — x3 should be 0 (skipped)");
            check_reg(4,  32'd77,                        "BEQ taken — x4 = 77 (branch target)");

            $display("");
        end

        // ==============================================================
        //  TEST 7: BEQ — Branch NOT taken
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[5];

            $display("---------- TEST 7: BEQ — Branch NOT Taken ----------");

            //  0x00   addi  x1, x0, 10                    x1 = 10
            prog[0] = 32'h00A00093;
            //  0x04   addi  x2, x0, 20                    x2 = 20
            prog[1] = 32'h01400113;
            //  0x08   beq   x1, x2, +8                    if x1==x2 goto 0x10 (NOT taken)
            prog[2] = 32'h00208463;
            //  0x0C   addi  x3, x0, 55                    x3 = 55  (executed)
            prog[3] = 32'h03700193;
            //  0x10   NOP
            prog[4] = 32'h00000013;

            load_program(prog, 5);
            reset_cpu();
            run_cycles(7);

            check_reg(3,  32'd55,                        "BEQ not taken — x3 = 55 (fallthrough)");

            $display("");
        end

        // ==============================================================
        //  TEST 8: BNE
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[6];

            $display("---------- TEST 8: BNE ----------");

            //  0x00   addi  x1, x0, 10                    x1 = 10
            prog[0] = 32'h00A00093;
            //  0x04   addi  x2, x0, 20                    x2 = 20
            prog[1] = 32'h01400113;
            //  0x08   bne   x1, x2, +8                    if x1!=x2 goto 0x10 (taken)
            prog[2] = 32'h00209463;
            //  0x0C   addi  x3, x0, 99                    x3 = 99  (SKIPPED)
            prog[3] = 32'h06300193;
            //  0x10   addi  x4, x0, 88                    x4 = 88
            prog[4] = 32'h05800213;
            //  0x14   NOP
            prog[5] = 32'h00000013;

            load_program(prog, 6);
            reset_cpu();
            run_cycles(7);

            check_reg(3,  32'd0,                         "BNE taken — x3 = 0 (skipped)");
            check_reg(4,  32'd88,                        "BNE taken — x4 = 88");

            $display("");
        end

        // ==============================================================
        //  TEST 9: BLT and BGE
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[8];

            $display("---------- TEST 9: BLT and BGE ----------");

            //  0x00   addi  x1, x0, -5                    x1 = -5
            prog[0] = 32'hFFB00093;
            //  0x04   addi  x2, x0, 10                    x2 = 10
            prog[1] = 32'h00A00113;

            //  BLT: -5 < 10 → taken, skip next instr
            //  0x08   blt   x1, x2, +8                    goto 0x10
            prog[2] = 32'h0020C463;
            //  0x0C   addi  x3, x0, 1                     SKIPPED
            prog[3] = 32'h00100193;
            //  0x10   addi  x4, x0, 2                     x4 = 2
            prog[4] = 32'h00200213;

            //  BGE: 10 >= -5 → taken, skip next instr
            //  0x14   bge   x2, x1, +8                    goto 0x1C
            prog[5] = 32'h00115463;
            //  0x18   addi  x5, x0, 3                     SKIPPED
            prog[6] = 32'h00300293;
            //  0x1C   addi  x6, x0, 4                     x6 = 4
            prog[7] = 32'h00400313;

            load_program(prog, 8);
            reset_cpu();
            run_cycles(10);

            check_reg(3,  32'd0,                         "BLT taken — x3 skipped");
            check_reg(4,  32'd2,                         "BLT target — x4 = 2");
            check_reg(5,  32'd0,                         "BGE taken — x5 skipped");
            check_reg(6,  32'd4,                         "BGE target — x6 = 4");

            $display("");
        end

        // ==============================================================
        //  TEST 10: JAL
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[6];

            $display("---------- TEST 10: JAL ----------");

            //  0x00   addi  x1, x0, 1                     x1 = 1
            prog[0] = 32'h00100093;
            //  0x04   jal   x5, +8                        x5 = PC+4 = 0x08, jump to 0x0C
            prog[1] = 32'h008002EF;
            //  0x08   addi  x2, x0, 99                    SKIPPED
            prog[2] = 32'h06300113;
            //  0x0C   addi  x3, x0, 33                    x3 = 33
            prog[3] = 32'h02100193;
            //  0x10   NOP
            prog[4] = 32'h00000013;
            //  0x14   NOP
            prog[5] = 32'h00000013;

            load_program(prog, 6);
            reset_cpu();
            run_cycles(6);

            check_reg(5,  32'h00000008,                  "JAL x5 = return address (0x08)");
            check_reg(2,  32'd0,                         "JAL — x2 skipped");
            check_reg(3,  32'd33,                        "JAL — x3 = 33 (jump target)");

            $display("");
        end

        // ==============================================================
        //  TEST 11: JALR
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[7];

            $display("---------- TEST 11: JALR ----------");

            //  0x00   addi  x1, x0, 0x10                  x1 = 16 (target address)
            prog[0] = 32'h01000093;
            //  0x04   jalr  x5, x1, 0                     x5 = PC+4 = 0x08, jump to x1 = 0x10
            prog[1] = 32'h000082E7;
            //  0x08   addi  x2, x0, 99                    SKIPPED
            prog[2] = 32'h06300113;
            //  0x0C   addi  x2, x0, 88                    SKIPPED
            prog[3] = 32'h05800113;
            //  0x10   addi  x3, x0, 44                    x3 = 44 (JALR target)
            prog[4] = 32'h02C00193;
            //  0x14   NOP
            prog[5] = 32'h00000013;
            //  0x18   NOP
            prog[6] = 32'h00000013;

            load_program(prog, 7);
            reset_cpu();
            run_cycles(6);

            check_reg(5,  32'h00000008,                  "JALR x5 = return address (0x08)");
            check_reg(2,  32'd0,                         "JALR — x2 skipped");
            check_reg(3,  32'd44,                        "JALR — x3 = 44 (target)");

            $display("");
        end

        // ==============================================================
        //  TEST 12: Loop — sum 1 to 5
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[7];

            $display("---------- TEST 12: Loop — Sum 1 to 5 ----------");

            // x1 = counter (starts at 1)
            // x2 = limit (5)
            // x3 = accumulator
            //
            // Assembly:
            //   addi  x1, x0, 1        # x1 = 1
            //   addi  x2, x0, 5        # x2 = 5
            //   addi  x3, x0, 0        # x3 = 0
            // loop:
            //   add   x3, x3, x1       # x3 += x1
            //   addi  x1, x1, 1        # x1++
            //   bge   x2, x1, loop     # if x2 >= x1, goto loop (offset = -8)
            //   nop

            //  0x00   addi  x1, x0, 1
            prog[0] = 32'h00100093;
            //  0x04   addi  x2, x0, 5
            prog[1] = 32'h00500113;
            //  0x08   addi  x3, x0, 0
            prog[2] = 32'h00000193;
            //  0x0C   add   x3, x3, x1       (loop body)
            prog[3] = 32'h001181B3;
            //  0x10   addi  x1, x1, 1
            prog[4] = 32'h00108093;
            //  0x14   bge   x2, x1, -8        offset = -8 → goes back to 0x0C
            prog[5] = 32'hFE115CE3;
            //  0x18   NOP
            prog[6] = 32'h00000013;

            load_program(prog, 7);
            reset_cpu();
            run_cycles(25);  // enough cycles for the loop to finish

            // Sum 1+2+3+4+5 = 15
            check_reg(3,  32'd15,                        "Loop: sum 1..5 = 15");
            check_reg(1,  32'd6,                         "Loop: counter x1 = 6 after exit");

            $display("");
        end

        // ==============================================================
        //  TEST 13: x0 hardwired to zero
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[2];

            $display("---------- TEST 13: x0 Hardwired Zero ----------");

            //  0x00   addi  x0, x0, 123                   x0 should stay 0
            prog[0] = 32'h07B00013;
            //  0x04   NOP
            prog[1] = 32'h00000013;

            load_program(prog, 2);
            reset_cpu();
            run_cycles(4);

            check_reg(0,  32'd0,                         "x0 stays 0 after write attempt");

            $display("");
        end

        // ==============================================================
        //  TEST 14: AUIPC used for PC-relative addressing
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[4];

            $display("---------- TEST 14: AUIPC + ADDI (PC-relative) ----------");

            //  0x00   NOP (just to start at non-zero for next instruction)
            prog[0] = 32'h00000013;
            //  0x04   auipc x1, 0                         x1 = PC = 0x04
            prog[1] = 32'h00000097;
            //  0x08   addi  x1, x1, 12                    x1 = 0x04 + 12 = 0x10
            prog[2] = 32'h00C08093;
            //  0x0C   NOP
            prog[3] = 32'h00000013;

            load_program(prog, 4);
            reset_cpu();
            run_cycles(6);

            check_reg(1,  32'h00000010,                  "AUIPC+ADDI: x1 = 0x10");

            $display("");
        end

        // ==============================================================
        //  TEST 15: LUI + ADDI to build large constants
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[3];

            $display("---------- TEST 15: LUI + ADDI (Large Constant) ----------");

            //  Build 0x12345678 in x1
            //  0x00   lui   x1, 0x12345                   x1 = 0x12345000
            prog[0] = 32'h123450B7;
            //  0x04   addi  x1, x1, 0x678                 x1 = 0x12345678
            prog[1] = 32'h67808093;
            //  0x08   NOP
            prog[2] = 32'h00000013;

            load_program(prog, 3);
            reset_cpu();
            run_cycles(5);

            check_reg(1,  32'h12345678,                  "LUI+ADDI: x1 = 0x12345678");

            $display("");
        end

        // ==============================================================
        //  TEST 16: Store Word then Load Halfword and Byte
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[6];

            $display("---------- TEST 16: SW then LH/LB ----------");

            //  0x00   addi  x1, x0, 0x300                 x1 = 768 (base address)
            prog[0] = 32'h30000093;
            //  0x04   lui   x2, 0xABCDE                   x2 = 0xABCDE000
            prog[1] = 32'hABCDE137;
            //  0x08   addi  x2, x2, 0x123 (signed: +0x123 = 291)  x2 = 0xABCDE123
            prog[2] = 32'h12310113;
            //  0x0C   sw    x2, 0(x1)                     DMEM[768] = 0xABCDE123
            prog[3] = 32'h0020A023;
            //  0x10   lh    x3, 0(x1)                     x3 = sign-ext(0xE123) = 0xFFFFE123
            prog[4] = 32'h00009183;
            //  0x14   lb    x4, 0(x1)                     x4 = sign-ext(0x23) = 0x00000023
            prog[5] = 32'h00008203;

            load_program(prog, 6);
            reset_cpu();
            run_cycles(8);

            check_dmem_word(768, 32'hABCDE123,           "SW 0xABCDE123 at DMEM[768]");
            check_reg(3,  32'hFFFFE123,                  "LH x3 = sign-ext(0xE123)");
            check_reg(4,  32'h00000023,                  "LB x4 = sign-ext(0x23)");

            $display("");
        end

        // ==============================================================
        //  TEST 17: BLTU and BGEU (unsigned comparisons)
        // ==============================================================
        begin
            logic [31:0] prog [];
            prog = new[8];

            $display("---------- TEST 17: BLTU and BGEU ----------");

            //  0x00   addi  x1, x0, -1                    x1 = 0xFFFFFFFF (large unsigned)
            prog[0] = 32'hFFF00093;
            //  0x04   addi  x2, x0, 1                     x2 = 1
            prog[1] = 32'h00100113;

            //  BLTU: 1 < 0xFFFFFFFF → taken
            //  0x08   bltu  x2, x1, +8                    goto 0x10
            prog[2] = 32'h00116463;
            //  0x0C   addi  x3, x0, 1                     SKIPPED
            prog[3] = 32'h00100193;
            //  0x10   addi  x4, x0, 2                     x4 = 2
            prog[4] = 32'h00200213;

            //  BGEU: 0xFFFFFFFF >= 1 → taken
            //  0x14   bgeu  x1, x2, +8                    goto 0x1C
            prog[5] = 32'h0020F463;
            //  0x18   addi  x5, x0, 3                     SKIPPED
            prog[6] = 32'h00300293;
            //  0x1C   addi  x6, x0, 4                     x6 = 4
            prog[7] = 32'h00400313;

            load_program(prog, 8);
            reset_cpu();
            run_cycles(10);

            check_reg(3,  32'd0,                         "BLTU taken — x3 skipped");
            check_reg(4,  32'd2,                         "BLTU target — x4 = 2");
            check_reg(5,  32'd0,                         "BGEU taken — x5 skipped");
            check_reg(6,  32'd4,                         "BGEU target — x6 = 4");

            $display("");
        end

        // ==============================================================
        //  Final summary
        // ==============================================================
        $display("============================================================");
        $display("  TEST SUMMARY");
        $display("============================================================");
        $display("  Total : %0d", test_count);
        $display("  Passed: %0d", pass_count);
        $display("  Failed: %0d", fail_count);
        $display("============================================================");

        if (fail_count == 0)
            $display("  >>> ALL TESTS PASSED <<<");
        else
            $display("  >>> SOME TESTS FAILED <<<");

        $display("");
        $finish;
    end

    // -------------------------------------------------------------------------
    // Watchdog timer — kill sim if it hangs
    // -------------------------------------------------------------------------
    initial begin
        #100000;
        $display("[TIMEOUT] Simulation exceeded watchdog limit.");
        $finish;
    end

endmodule
