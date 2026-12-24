module alu_control (
    input  logic [2:0] alu_op,
    input  logic [2:0] funct3,
    input  logic [6:0] funct7,

    output logic [3:0] alu_opcode
);

always_comb begin

    // Default: ADD
    alu_opcode = 4'b0000;

    case (alu_op)

        // LOAD / STORE / AUIPC / JALR
        3'b000: begin
            alu_opcode = 4'b0000;       // ADD
        end

        // R-TYPE
        3'b001: begin

            case (funct3)

                3'b000: begin
                    if (funct7 == 7'b0100000)
                        alu_opcode = 4'b0001; // SUB
                    else
                        alu_opcode = 4'b0000; // ADD
                end

                3'b001: alu_opcode = 4'b0101; // SLL
                3'b010: alu_opcode = 4'b1000; // SLT
                3'b011: alu_opcode = 4'b1001; // SLTU
                3'b100: alu_opcode = 4'b0100; // XOR
                3'b101: begin
                    if (funct7 == 7'b0100000)
                        alu_opcode = 4'b0111; // SRA
                    else
                        alu_opcode = 4'b0110; // SRL
                end
                3'b110: alu_opcode = 4'b0011; // OR
                3'b111: alu_opcode = 4'b0010; // AND

                default: alu_opcode = 4'b0000;

            endcase
        end


        // I-TYPE ALU
        3'b010: begin

            case (funct3)

                3'b000: alu_opcode = 4'b0000; // ADDI
                3'b010: alu_opcode = 4'b1000; // SLTI
                3'b011: alu_opcode = 4'b1001; // SLTIU
                3'b100: alu_opcode = 4'b0100; // XORI
                3'b110: alu_opcode = 4'b0011; // ORI
                3'b111: alu_opcode = 4'b0010; // ANDI
                3'b001: alu_opcode = 4'b0101; // SLLI

                3'b101: begin
                    if (funct7 == 7'b0100000)
                        alu_opcode = 4'b0111; // SRAI
                    else
                        alu_opcode = 4'b0110; // SRLI
                end

                default: alu_opcode = 4'b0000;

            endcase
        end


        // BRANCH
        // Branch Comparator already handles the condition.
        3'b011: begin
            alu_opcode = 4'b0000;         // ADD
        end


        // LUI
        3'b100: begin
            alu_opcode = 4'b1011;         // PASS B
        end


        default: begin
            alu_opcode = 4'b0000;
        end

    endcase

end

endmodule