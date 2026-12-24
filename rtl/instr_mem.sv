module instr_mem #(
    parameter int DEPTH     = 256,             // words, power of two
    parameter     INIT_FILE = "programs.mem"
)(
    input  logic [31:0] address,
    output logic [31:0] instruction
);

localparam int AW = $clog2(DEPTH);

logic [31:0] memory [0:DEPTH-1];

initial begin
    for (int i = 0; i < DEPTH; i++)
        memory[i] = 32'h00000013;
    $readmemh(INIT_FILE, memory);
end

assign instruction = memory[address[AW+1:2]];

endmodule
