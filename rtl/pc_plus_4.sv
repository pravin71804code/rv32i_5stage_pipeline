module pc_plus_4 #(
    parameter int WIDTH = 32
)(
    input  logic [WIDTH-1:0] pc,
    output logic [WIDTH-1:0] pc_plus_4
);

always_comb begin
    pc_plus_4 = pc + 4;
end

endmodule