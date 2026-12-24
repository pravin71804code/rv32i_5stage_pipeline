//--------------------------------------------------
// Pipelined CPU testbench
// 1. directed tests (results + cycle count)
// 2. random programs checked against a reference model
//--------------------------------------------------

`timescale 1ns/1ps

module pipelined_cpu_tb;

    localparam int IWORDS = 256;
    localparam int DWORDS = 256;
    localparam int MAX_STEPS = 2000;
    localparam logic [31:0] NOP   = 32'h00000013;
    localparam logic [31:0] ECALL = 32'h00000073;

    int num_random;

    logic clk = 0, rst = 1, halted;
    logic [31:0] pc_out, alu_result_out, writeback_data_out;
    always #5 clk = ~clk;

    pipelined_cpu dut (.*);

    int errors = 0, checks = 0;

    task automatic check(input logic [31:0] actual, expected, input string what);
        checks++;
        if (actual !== expected) begin
            errors++;
            if (errors <= 20)
                $display("[FAIL] %s: got %08h, expected %08h", what, actual, expected);
        end
    endtask

    // ------------------------------------------------------------------
    // Reference model
    // ------------------------------------------------------------------
    typedef struct {
        logic [31:0] pc;
        logic        we;
        logic [4:0]  rd;
        logic [31:0] value;
    } retire_t;

    logic [31:0] prog [IWORDS];
    logic [31:0] m_reg [32];
    logic [7:0]  m_mem [DWORDS*4];
    retire_t     trace [$];

    // Returns 1 if the program reaches ECALL/EBREAK legally.
    function automatic bit run_model();
        logic [31:0] pc, ins, a, b, i_imm, s_imm, b_imm, j_imm, v, npc, ea;
        logic [4:0]  rd;
        logic [2:0]  f3;
        bit          we, taken;
        trace.delete();
        foreach (m_reg[i]) m_reg[i] = 0;
        foreach (m_mem[i]) m_mem[i] = 0;
        pc = 0;
        for (int step = 0; step < MAX_STEPS; step++) begin
            if (pc[1:0] != 0 || pc >= IWORDS*4) return 0;
            ins = prog[pc/4];
            rd = ins[11:7]; f3 = ins[14:12];
            a = m_reg[ins[19:15]]; b = m_reg[ins[24:20]];
            i_imm = 32'($signed(ins[31:20]));
            s_imm = 32'($signed({ins[31:25], ins[11:7]}));
            b_imm = 32'($signed({ins[31], ins[7], ins[30:25], ins[11:8], 1'b0}));
            j_imm = 32'($signed({ins[31], ins[19:12], ins[20], ins[30:21], 1'b0}));
            v = 0; we = 1; npc = pc + 4;
            case (ins[6:0])
                7'h33, 7'h13: begin
                    if (ins[6:0] == 7'h13) b = i_imm;
                    case (f3)
                        0: v = (ins[6:0] == 7'h33 && ins[30]) ? a - b : a + b;
                        1: v = a << b[4:0];
                        2: v = {31'b0, $signed(a) < $signed(b)};
                        3: v = {31'b0, a < b};
                        4: v = a ^ b;
                        5: begin
                            v = a >> b[4:0];
                            if (ins[30] && a[31]) v |= ~(32'hFFFFFFFF >> b[4:0]);
                        end
                        6: v = a | b;
                        7: v = a & b;
                    endcase
                end
                7'h03: begin
                    ea = a + i_imm;
                    if (ea >= DWORDS*4) return 0;
                    if ((f3[1:0] == 1 && ea[0]) || (f3[1:0] == 2 && ea[1:0] != 0)) return 0;
                    v = {24'b0, m_mem[ea]};
                    if (f3[1:0] != 0) v[15:8] = m_mem[ea+1];
                    if (f3[1:0] == 2) v[31:16] = {m_mem[ea+3], m_mem[ea+2]};
                    if (f3 == 0) v = 32'($signed(v[7:0]));
                    if (f3 == 1) v = 32'($signed(v[15:0]));
                end
                7'h23: begin
                    ea = a + s_imm; we = 0;
                    if (ea >= DWORDS*4) return 0;
                    if ((f3 == 1 && ea[0]) || (f3 == 2 && ea[1:0] != 0)) return 0;
                    for (int i = 0; i < (1 << f3); i++) m_mem[ea+i] = b[8*i +: 8];
                end
                7'h63: begin
                    we = 0;
                    case (f3[2:1])
                        0: taken = (a == b);
                        2: taken = ($signed(a) < $signed(b));
                        default: taken = (a < b);
                    endcase
                    if (taken ^ f3[0]) npc = pc + b_imm;
                end
                7'h6F: begin v = pc + 4; npc = pc + j_imm; end
                7'h67: begin v = pc + 4; npc = (a + i_imm) & ~32'd1; end
                7'h37: v = {ins[31:12], 12'b0};
                7'h17: v = pc + {ins[31:12], 12'b0};
                7'h0F: we = 0;
                7'h73: begin
                    trace.push_back('{pc, 1'b0, 5'd0, 32'd0});
                    return 1;
                end
                default: return 0;
            endcase
            if (rd == 0) we = 0;
            if (we) m_reg[rd] = v;
            trace.push_back('{pc, we, rd, v});
            pc = npc;
        end
        return 0;
    endfunction

    // ------------------------------------------------------------------
    // Run on the CPU and compare. cycles = clocks from reset to halted.
    // ------------------------------------------------------------------
    task automatic run_cpu(input string name, output int cycles);
        int n = 0;
        retire_t e;
        rst = 1;
        for (int i = 0; i < IWORDS; i++) dut.instr_mem_inst.memory[i] = prog[i];
        for (int i = 0; i < DWORDS; i++) dut.data_mem_inst.memory[i] = 0;
        repeat (2) @(negedge clk);
        rst = 0;
        cycles = 0;
        while (!halted && cycles < 4*MAX_STEPS) begin
            // sampled mid-cycle, all signals settled
            if (dut.mem_wb.valid) begin
                if (n < trace.size()) begin
                    e = trace[n];
                    check(dut.mem_wb.pc, e.pc, $sformatf("%s, instruction %0d, pc", name, n));
                    check(32'(dut.mem_wb.reg_write && dut.mem_wb.rd != 0), 32'(e.we),
                          $sformatf("%s, pc %08h, write enable", name, e.pc));
                    if (e.we) begin
                        check(32'(dut.mem_wb.rd), 32'(e.rd), $sformatf("%s, pc %08h, rd", name, e.pc));
                        check(dut.writeback_data, e.value, $sformatf("%s, pc %08h, value", name, e.pc));
                    end
                end
                n++;
            end
            @(negedge clk);
            cycles++;
        end
        repeat (5) begin                       // nothing may retire after halt
            if (dut.mem_wb.valid) n++;
            @(negedge clk);
        end
        check(32'(halted), 1, {name, ", halted"});
        check(n, trace.size(), {name, ", retired instructions"});
        for (int i = 1; i < 32; i++)
            check(dut.reg_file_inst.registers[i], m_reg[i], $sformatf("%s, final x%0d", name, i));
        for (int i = 0; i < DWORDS; i++)
            check(dut.data_mem_inst.memory[i],
                  {m_mem[4*i+3], m_mem[4*i+2], m_mem[4*i+1], m_mem[4*i]},
                  $sformatf("%s, final word %0d", name, i));
    endtask

    // ------------------------------------------------------------------
    // Encoders
    // ------------------------------------------------------------------
    function automatic logic [31:0] r_type(int f7, int rs2, int rs1, int f3, int rd);
        return {7'(f7), 5'(rs2), 5'(rs1), 3'(f3), 5'(rd), 7'h33};
    endfunction
    function automatic logic [31:0] i_type(int op, int imm, int rs1, int f3, int rd);
        return {12'(imm), 5'(rs1), 3'(f3), 5'(rd), 7'(op)};
    endfunction
    function automatic logic [31:0] s_type(int imm, int rs2, int rs1, int f3);
        logic [11:0] m = 12'(imm);
        return {m[11:5], 5'(rs2), 5'(rs1), 3'(f3), m[4:0], 7'h23};
    endfunction
    function automatic logic [31:0] b_type(int imm, int rs2, int rs1, int f3);
        logic [12:0] m = 13'(imm);
        return {m[12], m[10:5], 5'(rs2), 5'(rs1), 3'(f3), m[4:1], m[11], 7'h63};
    endfunction
    function automatic logic [31:0] jal(int imm, int rd);
        logic [20:0] m = 21'(imm);
        return {m[20], m[10:1], m[11], m[19:12], 5'(rd), 7'h6F};
    endfunction
    function automatic logic [31:0] addi(int rd, int rs1, int imm);
        return i_type('h13, imm, rs1, 0, rd);
    endfunction

    // ------------------------------------------------------------------
    // Directed programs
    // ------------------------------------------------------------------
    // cycles = instructions + 4 + penalty
    task automatic directed(input string name, input logic [31:0] code [],
                            input int rd, input logic [31:0] value, input int penalty);
        int cycles, errors_before = errors;
        foreach (prog[i]) prog[i] = NOP;
        foreach (code[i]) prog[i] = code[i];
        if (!run_model()) begin
            errors++;
            $display("[FAIL] %s: program is not legal", name);
            return;
        end
        check(m_reg[rd], value, {name, ", hand-computed result"});
        run_cpu(name, cycles);
        check(cycles, trace.size() + 4 + penalty, {name, ", cycle count"});
        $display("[%s] %s (%0d instructions, %0d cycles)",
                 errors == errors_before ? "PASS" : "FAIL", name, trace.size(), cycles);
    endtask

    task automatic run_directed();
        directed("forward from MEM and WB",
            '{addi(1,0,5), addi(2,1,3), r_type(0,1,2,0,3), r_type('h20,1,3,0,4), ECALL}, 4, 8, 0);
        directed("newest value wins",
            '{addi(1,0,1), addi(1,1,1), addi(1,1,1), r_type(0,1,1,0,2), ECALL}, 2, 6, 0);
        directed("register file write-through",
            '{addi(1,0,7), NOP, NOP, addi(2,1,1), ECALL}, 2, 8, 0);
        directed("x0 is never forwarded",
            '{addi(0,0,9), addi(1,0,1), r_type(0,0,0,0,2), ECALL}, 2, 0, 0);
        directed("load-use stalls once",
            '{addi(1,0,42), s_type(8,1,0,2), i_type('h03,8,0,2,2), addi(3,2,1), ECALL}, 3, 43, 1);
        directed("load then unrelated use, no stall",
            '{addi(1,0,42), s_type(8,1,0,2), i_type('h03,8,0,2,2), NOP, addi(3,2,1), ECALL}, 3, 43, 0);
        directed("LUI field matching load rd, no stall",
            '{i_type('h03,0,0,2,2), 32'h00210237, ECALL}, 4, 32'h00210000, 0);
        directed("load to store data",
            '{addi(1,0,-2), s_type(0,1,0,2), i_type('h03,0,0,2,2), s_type(4,2,0,2),
              i_type('h03,4,0,2,3), ECALL}, 3, 32'hFFFFFFFE, 1);
        directed("byte and halfword sign extension",
            '{addi(1,0,'h80), s_type(3,1,0,0), i_type('h03,3,0,0,2), i_type('h03,2,0,1,3),
              i_type('h03,2,0,5,4), i_type('h03,3,0,4,5), r_type(0,3,2,0,6), ECALL},
            6, 32'hFFFF7F80, 0);
        directed("taken branch flushes two",
            '{addi(1,0,1), b_type(12,1,1,0), addi(1,0,99), addi(1,0,98), addi(2,1,1), ECALL}, 2, 2, 2);
        directed("untaken branch is free",
            '{addi(1,0,1), b_type(12,0,1,0), addi(1,1,1), addi(1,1,1), ECALL}, 1, 3, 0);
        directed("JAL link",
            '{jal(12,1), addi(2,0,99), addi(2,0,98), addi(2,1,0), ECALL}, 2, 4, 2);
        directed("JALR with forwarded target",
            '{addi(1,0,17), i_type('h67,0,1,0,3), addi(2,0,99), addi(2,0,98), addi(2,3,0), ECALL}, 2, 8, 2);
        directed("backward loop, sum 1..10",
            '{addi(1,0,10), addi(2,0,0), r_type(0,1,2,0,2), addi(1,1,-1), b_type(-8,0,1,1), ECALL},
            2, 55, 18);
        directed("FENCE is a NOP",
            '{addi(1,0,3), 32'h0FF0000F, addi(1,1,1), ECALL}, 1, 4, 0);
        directed("EBREAK halts, younger instructions dropped",
            '{addi(1,0,3), 32'h00100073, addi(1,0,99), s_type(0,1,0,2)}, 1, 3, 0);
        directed("branch over ECALL does not halt",
            '{b_type(8,0,0,0), ECALL, addi(1,0,6), ECALL}, 1, 6, 2);
    endtask

    // ------------------------------------------------------------------
    // Random programs: few registers so that hazards are frequent
    // ------------------------------------------------------------------
    function automatic int rreg(); return $urandom_range(0, 7); endfunction

    task automatic random_program();
        int n = $urandom_range(20, 100), f3, i = 0, size;
        foreach (prog[k]) prog[k] = NOP;
        for (int k = 1; k < 8; k++) begin
            prog[i++] = {20'($urandom), 5'(k), 7'h37};
            prog[i++] = addi(k, k, $urandom);
        end
        n += i;
        while (i < n) begin
            case ($urandom_range(0, 15))
                0,1,2,3: begin
                    f3 = $urandom_range(0,7);
                    prog[i++] = r_type((f3 == 0 || f3 == 5) ? 32*$urandom_range(0,1) : 0,
                                       rreg(), rreg(), f3, rreg());
                end
                4,5,6: begin
                    f3 = $urandom_range(0,7);
                    if (f3 == 1)      prog[i++] = i_type('h13, $urandom_range(0,31), rreg(), 1, rreg());
                    else if (f3 == 5) prog[i++] = i_type('h13, $urandom_range(0,31) + 1024*$urandom_range(0,1),
                                                         rreg(), 5, rreg());
                    else              prog[i++] = i_type('h13, $urandom, rreg(), f3, rreg());
                end
                7: prog[i++] = {20'($urandom), 5'(rreg()), $urandom_range(0,1) ? 7'h37 : 7'h17};
                8,9: begin                     // load, fixed address
                    f3 = $urandom_range(0,4); if (f3 == 3) f3 = 5;
                    size = 1 << (f3 % 4);
                    prog[i++] = i_type('h03, $urandom_range(0,31) & ~(size-1), 0, f3, rreg());
                end
                10: begin                      // store, fixed address
                    f3 = $urandom_range(0,2);
                    prog[i++] = s_type($urandom_range(0,31) & ~((1<<f3)-1), rreg(), 0, f3);
                end
                11: begin                      // address computed just before use
                    int p = $urandom_range(1,7);
                    prog[i++] = i_type('h13, 'h1C, rreg(), 7, p);
                    if ($urandom_range(0,1)) prog[i++] = i_type('h03, 4*$urandom_range(0,3), p, 2, rreg());
                    else                     prog[i++] = s_type(4*$urandom_range(0,3), rreg(), p, 2);
                end
                12,13: begin                   // forward branch
                    f3 = $urandom_range(0,5); if (f3 > 1) f3 += 2;
                    prog[i++] = b_type(4*$urandom_range(1,4), rreg(), rreg(), f3);
                end
                14: prog[i++] = jal(4*$urandom_range(1,4), rreg());
                15: begin                      // JALR through a fresh AUIPC
                    int p = $urandom_range(1,7);
                    prog[i++] = {20'd0, 5'(p), 7'h17};
                    prog[i++] = i_type('h67, 4*$urandom_range(2,5) + $urandom_range(0,1), p, 0, rreg());
                end
            endcase
        end
        prog[n + 6] = ECALL;
    endtask

    task automatic run_random();
        int cycles, rejected = 0, instructions = 0, total = 0, errors_before = errors;
        for (int t = 0; t < num_random; t++) begin
            random_program();
            while (!run_model()) begin
                rejected++;
                random_program();
            end
            run_cpu($sformatf("random %0d", t), cycles);
            instructions += trace.size();
            total += cycles;
        end
        $display("[%s] %0d random programs, %0d instructions, CPI %0.2f (%0d illegal programs regenerated)",
                 errors == errors_before ? "PASS" : "FAIL", num_random, instructions,
                 real'(total) / instructions, rejected);
    endtask

    // Hazard events actually exercised
    int c_stall, c_flush, c_mem_a, c_mem_b, c_wb_a, c_wb_b;
    always @(negedge clk) if (!rst && dut.id_ex.valid) begin
        if (dut.hazard_inst.load_use) c_stall++;
        if (dut.ex_redirect)          c_flush++;
        if (dut.forward_a == 2'b10)   c_mem_a++;
        if (dut.forward_b == 2'b10)   c_mem_b++;
        if (dut.forward_a == 2'b01)   c_wb_a++;
        if (dut.forward_b == 2'b01)   c_wb_b++;
    end

    initial begin
        if (!$value$plusargs("programs=%d", num_random)) num_random = 500;
        #1;
        run_directed();
        run_random();
        $display("Events: %0d load-use stalls, %0d flushes, forwards MEM %0d/%0d, WB %0d/%0d",
                 c_stall, c_flush, c_mem_a, c_mem_b, c_wb_a, c_wb_b);
        $display("%s: %0d checks, %0d errors", errors == 0 ? "ALL TESTS PASSED" : "TESTS FAILED", checks, errors);
        $finish;
    end

endmodule
