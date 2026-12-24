module PC (
    input  logic        clk,
    input  logic        rst,
    input  logic        enable,
    input  logic [31:0] pc_next,
    output logic [31:0] pc
);

always_ff @(posedge clk) begin
    if (rst)
        pc <= 32'd0;
    else if (enable)
        pc <= pc_next;
end

endmodule
