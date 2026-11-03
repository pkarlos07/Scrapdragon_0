module reservation_station
import rv32im_types::*;
#(
    parameter RS_DEPTH = 8,
    parameter RS_DEPTH_LOG2 = $clog2(DEPTH),
    parameter BROADCAST_WIDTH = 3,
    parameter BROADCAST_WIDTH_LOG2 = $clog2(BROADCAST_WIDTH)
)
(
    input                   clk,
    input                   reset,
    input   stage_reg_t     input_stage,

    input   logic [31:0]    forwarding_broadcast_data [4],
    input   logic [5:0]     forwarding_broadcast_addr [4],

    output  stage_reg_t     output_stage
);

    stage_reg_t rstation_int [RS_DEPTH];
    

    always_comb begin

    end

    always_ff @(posedge clk) begin

    end

endmodule : reservation_station