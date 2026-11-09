module s_commit
import rv32im_types::*;
(
    // input   logic       clk,
    input   logic       rst,
    
    input   logic       rob_empty,

    output  logic       rob_commit,
    input   rob_entry   cm_rob_entry,
    input   rob_entry   peek_rob_entry,
    input   logic   [(PRF_BITS-1):0]    raaft_old_paddr,

    output  logic   [4:0]               raaft_cm_rd_addr,
    output  logic   [(PRF_BITS-1):0]    raaft_new_aaddr,
    output  logic                       raaft_cm_we,

    // prf dealloc logic
    output  logic                       prf_dealloc,
    output  logic   [(PRF_BITS-1):0]    prf_old_paddr
);

always_comb begin
    rob_commit      = '0;
    raaft_cm_rd_addr      = '0;
    raaft_new_aaddr       = '0;
    raaft_cm_we     = '0;
    prf_dealloc     = '0;
    prf_old_paddr   = '0;
    if (peek_rob_entry.done && !rob_empty && !rst) begin // done = 1'b1 if ready to commit
        rob_commit      = 1'b1;          // TODO: Edit ROB for combinational 'pop', returning top entry
        raaft_cm_rd_addr      = cm_rob_entry.rd_aaddr;
        raaft_new_aaddr       = cm_rob_entry.rd_paddr;
        raaft_cm_we     = '1;
        prf_old_paddr   = raaft_old_paddr;
        prf_dealloc     = (cm_rob_entry.rd_aaddr != '0) && (raaft_old_paddr != '0);
    end
end


endmodule : s_commit