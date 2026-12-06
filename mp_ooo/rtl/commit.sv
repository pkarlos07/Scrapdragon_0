module s_commit
import rv32im_types::*;
(
    // input   logic       clk,
    // input   logic       rst,
    
    output  logic                       flush, br_valid,
    output  logic   [31:0]              cm_br_target,
    output  logic                       cm_br_taken,
    // output  logic   [31:0]              br_pc, // not currently used for gshare
    output  pht_entry_t                 cm_pht_old,

    output  logic   [COMMIT_BITS:0]     rob_commit,
    input   rob_entry                   cm_rob_entry            [COMMIT_WIDTH],

    input   logic   [(PRF_BITS-1):0]    raaft_old_paddr         [COMMIT_WIDTH],
    output  logic   [4:0]               raaft_cm_rd_addr        [COMMIT_WIDTH],
    output  logic   [(PRF_BITS-1):0]    raaft_new_aaddr         [COMMIT_WIDTH],
    output  logic                       raaft_cm_we             [COMMIT_WIDTH],

    // prf dealloc logic
    output  logic                       prf_dealloc             [COMMIT_WIDTH],
    output  logic   [(PRF_BITS-1):0]    prf_old_paddr           [COMMIT_WIDTH],
    output  logic   [(PRF_BITS-1):0]    prf_aaddr_validate      [COMMIT_WIDTH],

    // lsq logic
    output  logic   [COMMIT_BITS:0]     lsq_commit,
    output  logic   [(LSQ_BITS-1):0]    lsq_commit_idx          [COMMIT_WIDTH],
    output  logic   [(LSQ_BITS-1):0]    lsq_flush_tail
);

assign prf_old_paddr    = raaft_old_paddr;

always_comb begin
    for (integer i=0; i<COMMIT_WIDTH; i++) begin
        raaft_cm_rd_addr[i]     = '0;
        raaft_new_aaddr[i]      = '0;
        raaft_cm_we[i]          = '0;
        prf_dealloc[i]          = '0;
        prf_aaddr_validate[i]   = '0;
        lsq_commit_idx[i]       = '0;
    end
    rob_commit          = '0;
    flush               = '0;
    cm_br_target        = '0;
    cm_br_taken         = '0;
    br_valid            = '0;
    // br_pc               = '0;
    cm_pht_old          = '0;
    lsq_commit          = '0;
    lsq_flush_tail      = '0;
    for (integer i=0; i<COMMIT_WIDTH; i++) begin // commit until we find a waiting instruction
        if (cm_rob_entry[i].done && cm_rob_entry[i].valid) begin
            if (br_valid && cm_rob_entry[i].is_branch) begin
                break;
            end
            rob_commit = rob_commit + 1'd1;
            raaft_cm_rd_addr[i]     = cm_rob_entry[i].rd_aaddr;
            raaft_new_aaddr[i]      = cm_rob_entry[i].rd_paddr;
            raaft_cm_we[i]          = cm_rob_entry[i].rd_aaddr != 5'd0;
            prf_aaddr_validate[i]   = cm_rob_entry[i].rd_paddr;
            prf_dealloc[i]          = raaft_cm_we[i];
            if (cm_rob_entry[i].is_cond_branch) begin
                // is a conditional branch
                br_valid        = 1'b1;
                // br_pc           = cm_rob_entry[i].pc;
                cm_br_taken     = cm_rob_entry[i].br_taken;
                cm_pht_old      = cm_rob_entry[i].pht_old;
            end
            if (cm_rob_entry[i].is_branch &&
                (cm_rob_entry[i].br_prediction != cm_rob_entry[i].br_taken)) begin
                // any branch that is mispredicted
                flush           = 1'b1;
                cm_br_target    = cm_rob_entry[i].br_taken
                                ? cm_rob_entry[i].br_target
                                : cm_rob_entry[i].pc + 32'd4;
                lsq_flush_tail  = cm_rob_entry[i].lsq_idx;
                break;
            end
            if (cm_rob_entry[i].is_store) begin
                // commit store instructions in lsq
                lsq_commit_idx[lsq_commit]  = cm_rob_entry[i].lsq_idx;
                lsq_commit                  += (COMMIT_BITS + 1)'(1);
            end
        end else begin
            break;
        end
    end
end

endmodule : s_commit