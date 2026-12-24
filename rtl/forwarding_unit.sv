//--------------------------------------------------
// 00 = ID/EX, 01 = WB, 10 = MEM
// MEM has priority (newer value)
//--------------------------------------------------
module forwarding_unit (
    input  logic [4:0] ex_rs1,
    input  logic [4:0] ex_rs2,
    input  logic [4:0] mem_rd,
    input  logic       mem_reg_write,
    input  logic [4:0] wb_rd,
    input  logic       wb_reg_write,
    output logic [1:0] forward_a,   // 00 = ID/EX, 01 = WB, 10 = MEM
    output logic [1:0] forward_b
);

always_comb begin
    forward_a = 2'b00;
    forward_b = 2'b00;

    if (mem_reg_write && mem_rd != 5'd0 && mem_rd == ex_rs1)     forward_a = 2'b10;
    else if (wb_reg_write && wb_rd != 5'd0 && wb_rd == ex_rs1)   forward_a = 2'b01;

    if (mem_reg_write && mem_rd != 5'd0 && mem_rd == ex_rs2)     forward_b = 2'b10;
    else if (wb_reg_write && wb_rd != 5'd0 && wb_rd == ex_rs2)   forward_b = 2'b01;
end

endmodule
