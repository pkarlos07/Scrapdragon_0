module s_writeback
import rv32im_types::*;
#(
    parameter FUNCTIONAL_UNITS  = 4,
    parameter BROADCAST_WIDTH   = FUNCTIONAL_UNITS // need additional port for LSQ
)
(
    //input   logic               clk,
    input   logic                               rst,
    input   logic                               flush,

    output  logic   [(BROADCAST_WIDTH-1):0]     prf_wmask,
    output  logic   [31:0]                      prf_rd_v                    [BROADCAST_WIDTH],
    output  logic   [(PRF_BITS-1):0]            prf_rd_s                    [BROADCAST_WIDTH],
    output  logic   [31:0]                      forwarding_broadcast_data   [BROADCAST_WIDTH],
    output  logic   [(PRF_BITS-1):0]            forwarding_broadcast_addr   [BROADCAST_WIDTH],

    output  logic   [(ROB_BITS-1):0]            wb_rob_idx                  [FUNCTIONAL_UNITS], // For setting ROB to done
    output  logic                               wb_rob_done                 [FUNCTIONAL_UNITS],
    output  logic   [31:0]                      wb_rob_branch_target        [FUNCTIONAL_UNITS],
    output  logic                               wb_rob_branch_taken         [FUNCTIONAL_UNITS],

    input   stage_reg_t                         fu_wb_instr                 [FUNCTIONAL_UNITS],
    input   lsq_entry                           lsq_wb_instr,

    output  rvfi_t                              wb_rvfi                     [BROADCAST_WIDTH]
);

    stage_reg_t     wb_instr        [BROADCAST_WIDTH];
    for (integer i = 0; i < FUNCTIONAL_UNITS; i++) begin
        assign wb_instr[i] = fu_wb_instr[i];
    end
    assign wb_instr[MEM] = lsq_wb_instr;

    // always_ff @(posedge clk) begin
    //     for (integer i=0; i<FUNCTIONAL_UNITS; i++) begin
    //         $display(
    //             "WRITEBACK: pc_in=%h wb_rob_idx=%h wb_rob_done=%b",
    //             fu_wb_instr[i].pc,
    //             wb_rob_idx[i],
    //             wb_rob_done[i]
    //         );
    //     end
        
    // end

    // broadcast/forwarding:
    //      prf_rd_v[0] goes to forwarding_broadcast_data[0], etc
    always_comb begin
        forwarding_broadcast_addr = prf_rd_s;
        forwarding_broadcast_data = prf_rd_v;
    end

    //rob... bor... evil.. shaman... Im Healing... Financial Abundance....
    always_comb begin
        // handle rvfi signals
        for (integer i = 0; i < BROADCAST_WIDTH; i++) begin
            if (!rst && wb_instr[i].valid) begin
                wb_rvfi[i].inst = wb_instr[i].inst;
                wb_rvfi[i].rs1_addr = wb_instr[i].rs1_addr;
                wb_rvfi[i].rs2_addr = wb_instr[i].rs2_addr;
                wb_rvfi[i].rs1_rdata = (wb_instr[i].rs1_addr == 5'd0)
                        ? 32'd0 : wb_instr[i].rs1_v;
                wb_rvfi[i].rs2_rdata = (wb_instr[i].rs2_addr == 5'd0)
                        ? 32'd0 : wb_instr[i].rs2_v;
                if (wb_instr[i].regf_we && wb_instr[i].rd_addr != 5'd0) begin
                    wb_rvfi[i].rd_addr  = wb_instr[i].rd_addr;
                    wb_rvfi[i].rd_wdata = wb_instr[i].rd_v;
                end
                wb_rvfi[i].pc_rdata = wb_instr[i].pc;
                // we can assume the below since non-branch instructions will have br_taken set to 0
                wb_rvfi[i].pc_wdata = (wb_instr[i].br_taken) ? wb_instr[i].br_target : wb_instr[i].pc + 32'd4;
            end
        end
        // set rob to done
        for (integer i = 0; i < FUNCTIONAL_UNITS; i++) begin
            wb_rob_done[i] = '0;
            wb_rob_idx[i] = '0;
            wb_rob_branch_target[i] = '0;
            wb_rob_branch_taken[i]  = '0;
            wb_rvfi[i] = '0;
            if (!rst && wb_instr[i].valid) begin
                wb_rob_done[i] = '1;
                wb_rob_idx[i] = wb_instr[i].rob_addr;

                wb_rob_branch_target[i] = wb_instr[i].br_target;
                wb_rob_branch_taken[i]  = wb_instr[i].br_taken;
            end
        end
    end

    // update prf
    always_comb begin
        for (integer i = 0; i < BROADCAST_WIDTH; i++) begin
            if (rst || !wb_instr[i].valid || flush) begin
                prf_rd_v[i]     = 'x;
                prf_rd_s[i]     = '0;
                prf_wmask[i]    = '0;
            end else begin
                prf_rd_v[i]     = wb_instr[i].rd_v;
                prf_rd_s[i]     = wb_instr[i].rd_paddr;
                prf_wmask[i]    = !rst  && wb_instr[i].valid
                                        && wb_instr[i].regf_we
                                        && (wb_instr[i].rd_addr != '0)
                                        && (wb_instr[i].rd_paddr != '0);
            end
        end
    end


endmodule : s_writeback