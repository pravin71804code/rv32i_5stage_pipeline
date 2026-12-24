module branch_target_adder #(
    parameter int WIDTH = 32
)(
    input  logic [WIDTH-1:0] pc,
    input  logic [WIDTH-1:0] immediate,

    output logic [WIDTH-1:0] branch_target
);

assign branch_target = pc + immediate;

endmodule