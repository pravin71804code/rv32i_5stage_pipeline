module register_file (
    input  logic        clk,
    input  logic        rst,
    input  logic [4:0]  rs1,
    input  logic [4:0]  rs2,
    input  logic [4:0]  rd,
    input  logic [31:0] write_data,
    input  logic        write_enable,
    output logic [31:0] read_data1,
    output logic [31:0] read_data2
);

logic [31:0] registers [31:0];
logic        write_valid;

assign write_valid = write_enable && (rd != 5'd0);

always_comb begin
    if (rs1 == 5'd0)                      read_data1 = 32'd0;
    else if (write_valid && (rd == rs1))  read_data1 = write_data;
    else                                  read_data1 = registers[rs1];

    if (rs2 == 5'd0)                      read_data2 = 32'd0;
    else if (write_valid && (rd == rs2))  read_data2 = write_data;
    else                                  read_data2 = registers[rs2];
end

always_ff @(posedge clk) begin
    if (rst) begin
        for (int i = 0; i < 32; i++)
            registers[i] <= 32'd0;
    end
    else if (write_valid)
        registers[rd] <= write_data;
end

endmodule
