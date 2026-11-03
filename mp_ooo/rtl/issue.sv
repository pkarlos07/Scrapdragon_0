module s_fetch
import rv32im_types::*;
#(
    parameter RS_DEPTH = 8,
    parameter RS_DEPTH_LOG2 = $clog2(DEPTH)
)
(
    input                   clk,
    input                   reset,
    input   stage_reg_t     dp_is_stage_reg,

    input   logic [31:0]    forwarding_broadcast_data [4],
    input   logic [5:0]     forwarding_broadcast_addr [4],

    output  stage_reg_t     is_fu_stage_reg_int,
    output  stage_reg_t     is_fu_stage_reg_mem,
    output  stage_reg_t     is_fu_stage_reg_mdiv
);

    stage_reg_t rstation_int [RS_DEPTH];
    stage_reg_t rstation_mem [RS_DEPTH];
    stage_reg_t rstation_fdiv [RS_DEPTH];
    

    always_comb begin

    end

    always_ff @(posedge clk) begin

    end

endmodule : s_fetch