//--------------------------------------------------
// Data memory - byte enables, registered read (BRAM)
// address in MEM, read_data in WB, aligned accesses only
//--------------------------------------------------
module data_memory #(
    parameter int DEPTH = 256                  // words, power of two
)(
    input  logic        clk,
    input  logic [31:0] address,
    input  logic [31:0] write_data,
    input  logic        mem_write,
    input  logic [2:0]  funct3,
    output logic [31:0] read_data
);

localparam int AW = $clog2(DEPTH);

(* ram_style = "block" *) logic [31:0] memory [0:DEPTH-1];

logic [AW-1:0] word_address;
logic [3:0]    byte_enable;
logic [31:0]   write_word;

assign word_address = address[AW+1:2];

initial begin
    for (int i = 0; i < DEPTH; i++)
        memory[i] = 32'd0;
end

always_comb begin
    byte_enable = 4'b0000;
    write_word  = write_data;

    case (funct3)
        3'b000: begin                          // SB
            byte_enable = 4'b0001 << address[1:0];
            write_word  = {4{write_data[7:0]}};
        end
        3'b001: begin                          // SH
            byte_enable = address[1] ? 4'b1100 : 4'b0011;
            write_word  = {2{write_data[15:0]}};
        end
        3'b010: byte_enable = 4'b1111;         // SW
        default: ;
    endcase
end

always_ff @(posedge clk) begin
    if (mem_write) begin
        for (int i = 0; i < 4; i++)
            if (byte_enable[i])
                memory[word_address][8*i +: 8] <= write_word[8*i +: 8];
    end
    read_data <= memory[word_address];
end

endmodule
