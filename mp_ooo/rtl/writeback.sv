module s_writeback
import rv32im_types::*;
#(
    parameter BROADCAST_WIDTH = 4,
    parameter FUNCTIONAL_UNITS = BROADCAST_WIDTH
)
(
    input   logic               clk,
    input   logic               rst,

    output  logic   [(FUNCTIONAL_UNITS-1):0]    prf_wmask,
    output  logic   [31:0]                      prf_rd_v    [FUNCTIONAL_UNITS],
    output  logic   [(PRF_BITS-1):0]            prf_rd_s    [FUNCTIONAL_UNITS],

    input   stage_reg_t         fu_wb_instr                 [FUNCTIONAL_UNITS],

    output  stage_reg_t         wb_cm_instr                 [FUNCTIONAL_UNITS]
);

    // broadcast/forwarding?

    always_comb begin
        for (integer i = 0; i < FUNCTIONAL_UNITS; i++) begin
            if (rst || !fu_wb_instr[i].valid) begin
                prf_rd_v[i]     = 'x;
                prf_rd_s[i]     = '0;
                prf_wmask[i]    = '0;
            end else begin
                prf_rd_v[i]     = fu_wb_instr[i].rd_v;
                prf_rd_s[i]     = fu_wb_instr[i].rd_paddr;
                prf_wmask[i]    = 1'b1;
            end
        end
    end

    always_ff @(posedge clk) begin
        for (integer i = 0; i < FUNCTIONAL_UNITS; i++) begin
            if (rst) begin
                wb_cm_instr[i].valid    <= 1'b1;
            end else begin
                wb_cm_instr[i]          <= fu_wb_instr[i];
            end
        end
    end


endmodule : s_writeback