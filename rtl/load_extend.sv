//--------------------------------------------------
// Load data select and sign/zero extend
//--------------------------------------------------
module load_extend (
    input  logic [31:0] word,
    input  logic [1:0]  byte_offset,
    input  logic [2:0]  funct3,
    output logic [31:0] load_data
);

logic [7:0]  b;
logic [15:0] h;

assign b = word[8*byte_offset +: 8];
assign h = byte_offset[1] ? word[31:16] : word[15:0];

always_comb begin
    case (funct3)
        3'b000:  load_data = {{24{b[7]}},  b};  // LB
        3'b001:  load_data = {{16{h[15]}}, h};  // LH
        3'b010:  load_data = word;              // LW
        3'b100:  load_data = {24'b0, b};        // LBU
        3'b101:  load_data = {16'b0, h};        // LHU
        default: load_data = 32'b0;
    endcase
end

endmodule
