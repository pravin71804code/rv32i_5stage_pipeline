//--------------------------------------------------
// Load-use stall and branch/jump flush
//--------------------------------------------------
module hazard_unit (
    input  logic [4:0] id_rs1,
    input  logic [4:0] id_rs2,
    input  logic       id_uses_rs1,
    input  logic       id_uses_rs2,
    input  logic [4:0] ex_rd,
    input  logic       ex_mem_read,
    input  logic       ex_redirect,  // taken branch or jump in EX
    input  logic       ex_halt,      // ECALL / EBREAK in EX
    input  logic       halt_seen,    // ECALL / EBREAK is past EX

    output logic       pc_enable,
    output logic       if_id_enable,
    output logic       if_id_flush,
    output logic       id_ex_flush
);

logic load_use;

assign load_use = ex_mem_read && (ex_rd != 5'd0) &&
                  ((id_uses_rs1 && ex_rd == id_rs1) ||
                   (id_uses_rs2 && ex_rd == id_rs2));

assign pc_enable    = !load_use && !ex_halt && !halt_seen;
assign if_id_enable = !load_use;
assign if_id_flush  = ex_redirect || ex_halt || halt_seen;
assign id_ex_flush  = ex_redirect || ex_halt || load_use;

endmodule
