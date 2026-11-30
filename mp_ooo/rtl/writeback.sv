module s_writeback
import rv32im_types::*;
#(
    parameter FUNCTIONAL_UNITS  = 4,
    parameter BROADCAST_WIDTH   = FUNCTIONAL_UNITS + 1 // need additional port for LSQ
)
(
    //input   logic               clk,
    input   logic                               rst,
    input   logic                               flush,

    output  logic   [(BROADCAST_WIDTH-1):0]     prf_wmask,
    output  logic   [31:0]                      prf_rd_v    [BROADCAST_WIDTH],
    output  logic   [(PRF_BITS-1):0]            prf_rd_s    [BROADCAST_WIDTH],
    output  logic   [31:0]                      forwarding_broadcast_data    [BROADCAST_WIDTH],
    output  logic   [(PRF_BITS-1):0]            forwarding_broadcast_addr    [BROADCAST_WIDTH],

    output  logic   [(ROB_BITS-1):0]            wb_rob_idx                      [FUNCTIONAL_UNITS], // For setting ROB to done
    output  logic                               wb_rob_done                     [FUNCTIONAL_UNITS],
    output  logic   [31:0]                      wb_rob_branch_target            [FUNCTIONAL_UNITS],
    output  logic                               wb_rob_branch_taken             [FUNCTIONAL_UNITS],

    input   stage_reg_t                         fu_wb_instr                 [FUNCTIONAL_UNITS],
    input   stage_reg_t                         lsq_wb_instr,

    output  rvfi_t                              wb_rvfi                     [BROADCAST_WIDTH]
);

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
    // set rob to done
    always_comb begin
        for (integer i = 0; i < FUNCTIONAL_UNITS; i++) begin
            wb_rob_done[i] = '0;
            wb_rob_idx[i] = '0;
            wb_rob_branch_target[i] = '0;
            wb_rob_branch_taken[i]  = '0;
            wb_rvfi[i] = '0;
            if (!rst && fu_wb_instr[i].valid) begin
                wb_rob_done[i] = '1;
                wb_rob_idx[i] = fu_wb_instr[i].rob_addr;

                wb_rob_branch_target[i] = fu_wb_instr[i].br_target;
                wb_rob_branch_taken[i]  = fu_wb_instr[i].br_taken;

                wb_rvfi[i].inst = fu_wb_instr[i].inst;
                wb_rvfi[i].rs1_addr = fu_wb_instr[i].rs1_addr;
                wb_rvfi[i].rs2_addr = fu_wb_instr[i].rs2_addr;
                wb_rvfi[i].rs1_rdata = (fu_wb_instr[i].rs1_addr == 5'd0)
                        ? 32'd0 : fu_wb_instr[i].rs1_v;
                wb_rvfi[i].rs2_rdata = (fu_wb_instr[i].rs2_addr == 5'd0)
                        ? 32'd0 : fu_wb_instr[i].rs2_v;
                if (fu_wb_instr[i].regf_we && fu_wb_instr[i].rd_addr != 5'd0) begin
                    wb_rvfi[i].rd_addr  = fu_wb_instr[i].rd_addr;
                    wb_rvfi[i].rd_wdata = fu_wb_instr[i].rd_v;
                end
                wb_rvfi[i].pc_rdata = fu_wb_instr[i].pc;
                // we can assume the below since non-branch instructions will have br_taken set to 0
                wb_rvfi[i].pc_wdata = (fu_wb_instr[i].br_taken) ? fu_wb_instr[i].br_target : fu_wb_instr[i].pc + 32'd4;
            end
        end
    end

    // update prf
    always_comb begin
        for (integer i = 0; i < FUNCTIONAL_UNITS; i++) begin
            if (rst || !fu_wb_instr[i].valid || flush) begin
                prf_rd_v[i]     = 'x;
                prf_rd_s[i]     = '0;
                prf_wmask[i]    = '0;
            end else begin
                prf_rd_v[i]     = fu_wb_instr[i].rd_v;
                prf_rd_s[i]     = fu_wb_instr[i].rd_paddr;
                prf_wmask[i]    = !rst  && fu_wb_instr[i].valid
                                        && fu_wb_instr[i].regf_we
                                        && (fu_wb_instr[i].rd_addr != '0)
                                        && (fu_wb_instr[i].rd_paddr != '0);
            end
        end
    end


endmodule : s_writeback