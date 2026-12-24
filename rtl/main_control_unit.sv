module main_control_unit (
    input  logic [6:0] opcode,
    input  logic [2:0] funct3,

    output logic       reg_write,
    output logic       mem_read,
    output logic       mem_write,
    output logic       alu_src,
    output logic       alu_src_a,   // 0 = rs1_data, 1 = PC  (needed for AUIPC)
    output logic       branch,
    output logic       jump,
    output logic       jalr,        // 1 = target from rs1
    output logic       uses_rs1,    // for load-use check
    output logic       uses_rs2,
    output logic       halt,        // ECALL / EBREAK
    output logic [2:0] alu_op
);

always_comb begin

    // Safe defaults
    reg_write  = 1'b0;
    mem_read   = 1'b0;
    mem_write  = 1'b0;
    alu_src    = 1'b0;
    alu_src_a  = 1'b0;
    branch     = 1'b0;
    jump       = 1'b0;
    jalr       = 1'b0;
    uses_rs1   = 1'b0;
    uses_rs2   = 1'b0;
    halt       = 1'b0;
    alu_op     = 3'b000;

    case (opcode)

        // R-type
        7'b0110011: begin
            reg_write = 1'b1;
            alu_src   = 1'b0;
            alu_op    = 3'b001;
            uses_rs1  = 1'b1;
            uses_rs2  = 1'b1;
        end

        // I-type ALU
        7'b0010011: begin
            reg_write = 1'b1;
            alu_src   = 1'b1;
            alu_op    = 3'b010;
            uses_rs1  = 1'b1;
        end

        // LOAD
        7'b0000011: begin
            reg_write  = 1'b1;
            mem_read   = 1'b1;
            uses_rs1   = 1'b1;
            alu_src    = 1'b1;
            alu_op     = 3'b000;
        end

        // STORE
        7'b0100011: begin
            mem_write = 1'b1;
            uses_rs1  = 1'b1;
            uses_rs2  = 1'b1;
            alu_src   = 1'b1;
            alu_op    = 3'b000;
        end

        // BRANCH
        7'b1100011: begin
            branch  = 1'b1;
            alu_src = 1'b0;
            alu_op  = 3'b011;
            uses_rs1 = 1'b1;
            uses_rs2 = 1'b1;
        end

        // JAL
        7'b1101111: begin
            reg_write = 1'b1;
            jump      = 1'b1;
            alu_op    = 3'b000;
        end

        // JALR
        7'b1100111: begin
            reg_write = 1'b1;
            jump      = 1'b1;
            jalr      = 1'b1;
            uses_rs1  = 1'b1;
            alu_src   = 1'b1;
            alu_op    = 3'b000;
        end

        // LUI
        7'b0110111: begin
            reg_write = 1'b1;
            alu_src   = 1'b1;
            alu_op    = 3'b100;
        end

        // AUIPC  —  rd = PC + (imm << 12)
        7'b0010111: begin
            reg_write = 1'b1;
            alu_src   = 1'b1;       // B = immediate
            alu_src_a = 1'b1;       // A = PC  (not rs1)
            alu_op    = 3'b000;     // ADD
        end

        // ECALL / EBREAK
        7'b1110011: halt = (funct3 == 3'b000);

        // FENCE = NOP
        default: begin
            // Keep safe defaults
        end

    endcase

end

endmodule
