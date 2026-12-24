module pipelined_cpu
    import pipeline_pkg::*;
#(
    parameter IMEM_INIT = "programs.mem"
)(
    input  logic        clk,
    input  logic        rst,

    output logic [31:0] pc_out,
    output logic [31:0] alu_result_out,
    output logic [31:0] writeback_data_out,
    output logic        halted              // ECALL / EBREAK has completed
);

    if_id_t  if_id;
    id_ex_t  id_ex,  id_ex_next;
    ex_mem_t ex_mem, ex_mem_next;
    mem_wb_t mem_wb;

    logic        pc_enable, if_id_enable, if_id_flush, id_ex_flush;
    logic        ex_redirect;
    logic [31:0] ex_target;
    logic        halt_seen;
    logic [31:0] writeback_data;

    // --------------------------------------------------
    // IF
    // --------------------------------------------------

    logic [31:0] pc, pc_next, if_pc_plus_4, if_instruction;

    assign pc_next = ex_redirect ? ex_target : if_pc_plus_4;

    PC pc_inst (
        .clk     (clk),
        .rst     (rst),
        .enable  (pc_enable),
        .pc_next (pc_next),
        .pc      (pc)
    );

    pc_plus_4 if_pc_plus_4_inst (.pc(pc), .pc_plus_4(if_pc_plus_4));

    instr_mem #(.INIT_FILE(IMEM_INIT)) instr_mem_inst (
        .address     (pc),
        .instruction (if_instruction)
    );

    always_ff @(posedge clk) begin
        if (rst || if_id_flush)
            if_id <= '0;
        else if (if_id_enable)
            if_id <= '{valid: 1'b1, pc: pc, instruction: if_instruction};
    end

    // --------------------------------------------------
    // ID
    // --------------------------------------------------

    logic [2:0]  id_alu_op;
    logic        id_uses_rs1, id_uses_rs2;
    logic [31:0] id_instruction;

    assign id_instruction = if_id.instruction;

    main_control_unit control_inst (
        .opcode    (id_instruction[6:0]),
        .funct3    (id_instruction[14:12]),
        .reg_write (id_ex_next.reg_write),
        .mem_read  (id_ex_next.mem_read),
        .mem_write (id_ex_next.mem_write),
        .alu_src   (id_ex_next.alu_src),
        .alu_src_a (id_ex_next.alu_src_a),
        .branch    (id_ex_next.branch),
        .jump      (id_ex_next.jump),
        .jalr      (id_ex_next.jalr),
        .uses_rs1  (id_uses_rs1),
        .uses_rs2  (id_uses_rs2),
        .halt      (id_ex_next.halt),
        .alu_op    (id_alu_op)
    );

    alu_control alu_control_inst (
        .alu_op     (id_alu_op),
        .funct3     (id_instruction[14:12]),
        .funct7     (id_instruction[31:25]),
        .alu_opcode (id_ex_next.alu_opcode)
    );

    register_file reg_file_inst (
        .clk          (clk),
        .rst          (rst),
        .rs1          (id_instruction[19:15]),
        .rs2          (id_instruction[24:20]),
        .rd           (mem_wb.rd),
        .write_data   (writeback_data),
        .write_enable (mem_wb.reg_write),
        .read_data1   (id_ex_next.rs1_data),
        .read_data2   (id_ex_next.rs2_data)
    );

    imm_gen imm_gen_inst (
        .instruction (id_instruction),
        .immediate   (id_ex_next.immediate)
    );

    assign id_ex_next.valid  = if_id.valid;
    assign id_ex_next.pc     = if_id.pc;
    assign id_ex_next.rs1    = id_instruction[19:15];
    assign id_ex_next.rs2    = id_instruction[24:20];
    assign id_ex_next.rd     = id_instruction[11:7];
    assign id_ex_next.funct3 = id_instruction[14:12];

    hazard_unit hazard_inst (
        .id_rs1       (id_instruction[19:15]),
        .id_rs2       (id_instruction[24:20]),
        .id_uses_rs1  (id_uses_rs1),
        .id_uses_rs2  (id_uses_rs2),
        .ex_rd        (id_ex.rd),
        .ex_mem_read  (id_ex.mem_read),
        .ex_redirect  (ex_redirect),
        .ex_halt      (id_ex.halt),
        .halt_seen    (halt_seen),
        .pc_enable    (pc_enable),
        .if_id_enable (if_id_enable),
        .if_id_flush  (if_id_flush),
        .id_ex_flush  (id_ex_flush)
    );

    always_ff @(posedge clk) begin
        if (rst || id_ex_flush)
            id_ex <= '0;
        else
            id_ex <= id_ex_next;
    end

    // --------------------------------------------------
    // EX
    // --------------------------------------------------

    logic [1:0]  forward_a, forward_b;
    logic [31:0] ex_rs1_data, ex_rs2_data;
    logic [31:0] alu_a, alu_b, alu_result;
    logic [31:0] ex_pc_plus_4, ex_target_base, ex_target_sum;
    logic        branch_taken;

    forwarding_unit forwarding_inst (
        .ex_rs1        (id_ex.rs1),
        .ex_rs2        (id_ex.rs2),
        .mem_rd        (ex_mem.rd),
        .mem_reg_write (ex_mem.reg_write),
        .wb_rd         (mem_wb.rd),
        .wb_reg_write  (mem_wb.reg_write),
        .forward_a     (forward_a),
        .forward_b     (forward_b)
    );

    always_comb begin
        case (forward_a)
            2'b10:   ex_rs1_data = ex_mem.result;
            2'b01:   ex_rs1_data = writeback_data;
            default: ex_rs1_data = id_ex.rs1_data;
        endcase
        case (forward_b)
            2'b10:   ex_rs2_data = ex_mem.result;
            2'b01:   ex_rs2_data = writeback_data;
            default: ex_rs2_data = id_ex.rs2_data;
        endcase
    end

    assign alu_a = id_ex.alu_src_a ? id_ex.pc        : ex_rs1_data;
    assign alu_b = id_ex.alu_src   ? id_ex.immediate : ex_rs2_data;

    alu #(.WIDTH(32)) alu_inst (
        .a        (alu_a),
        .b        (alu_b),
        .opcode   (id_ex.alu_opcode),
        .result   (alu_result),
        .carry    (),
        .zero     (),
        .overflow (),
        .negative ()
    );

    branch_comparator branch_comp_inst (
        .rs1          (ex_rs1_data),
        .rs2          (ex_rs2_data),
        .funct3       (id_ex.funct3),
        .branch_taken (branch_taken)
    );

    // Branch, JAL: PC + imm. JALR: rs1 + imm with bit 0 cleared.
    assign ex_target_base = id_ex.jalr ? ex_rs1_data : id_ex.pc;

    branch_target_adder branch_target_inst (
        .pc            (ex_target_base),
        .immediate     (id_ex.immediate),
        .branch_target (ex_target_sum)
    );

    assign ex_target   = {ex_target_sum[31:1], ex_target_sum[0] & ~id_ex.jalr};
    assign ex_redirect = id_ex.jump || (id_ex.branch && branch_taken);

    pc_plus_4 ex_pc_plus_4_inst (.pc(id_ex.pc), .pc_plus_4(ex_pc_plus_4));

    assign ex_mem_next = '{
        valid:      id_ex.valid,
        pc:         id_ex.pc,
        result:     id_ex.jump ? ex_pc_plus_4 : alu_result,
        store_data: ex_rs2_data,
        rd:         id_ex.rd,
        funct3:     id_ex.funct3,
        reg_write:  id_ex.reg_write,
        mem_read:   id_ex.mem_read,
        mem_write:  id_ex.mem_write,
        halt:       id_ex.halt
    };

    always_ff @(posedge clk) begin
        if (rst) begin
            ex_mem    <= '0;
            halt_seen <= 1'b0;
        end
        else begin
            ex_mem    <= ex_mem_next;
            halt_seen <= halt_seen || id_ex.halt;
        end
    end

    // --------------------------------------------------
    // MEM
    // --------------------------------------------------

    logic [31:0] wb_mem_word;

    data_memory data_mem_inst (
        .clk        (clk),
        .address    (ex_mem.result),
        .write_data (ex_mem.store_data),
        .mem_write  (ex_mem.mem_write && !rst),
        .funct3     (ex_mem.funct3),
        .read_data  (wb_mem_word)
    );

    always_ff @(posedge clk) begin
        if (rst)
            mem_wb <= '0;
        else
            mem_wb <= '{
                valid:     ex_mem.valid,
                pc:        ex_mem.pc,
                result:    ex_mem.result,
                rd:        ex_mem.rd,
                funct3:    ex_mem.funct3,
                reg_write: ex_mem.reg_write,
                mem_read:  ex_mem.mem_read,
                halt:      ex_mem.halt
            };
    end

    // --------------------------------------------------
    // WB
    // --------------------------------------------------

    logic [31:0] load_data;

    load_extend load_extend_inst (
        .word        (wb_mem_word),
        .byte_offset (mem_wb.result[1:0]),
        .funct3      (mem_wb.funct3),
        .load_data   (load_data)
    );

    assign writeback_data = mem_wb.mem_read ? load_data : mem_wb.result;

    always_ff @(posedge clk) begin
        if (rst)
            halted <= 1'b0;
        else if (mem_wb.halt)
            halted <= 1'b1;
    end

    assign pc_out             = pc;
    assign alu_result_out     = alu_result;
    assign writeback_data_out = writeback_data;

endmodule
