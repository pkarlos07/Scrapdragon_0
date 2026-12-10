module s_issue
import rv32im_types::*;
#(
    parameter DEPTH = 8,
    parameter BROADCAST_WIDTH = 4,
    parameter FUNCTIONAL_UNITS = BROADCAST_WIDTH
)
(
    input   logic                       clk,
    input   logic                       rst,
    input   logic                       flush,

    input   logic   [31:0]              forwarding_broadcast_data   [BROADCAST_WIDTH],
    input   logic   [(PRF_BITS-1):0]    forwarding_broadcast_addr   [BROADCAST_WIDTH],
    input   logic                       forwarding_broadcast_valid  [BROADCAST_WIDTH],

    // we need to take inputs from decode and send some messages back
    input   stage_reg_t                 dp_is_instr                 [FUNCTIONAL_UNITS],
    input   logic                       dp_is_valid                 [FUNCTIONAL_UNITS],
    output  logic                       is_dp_full                  [FUNCTIONAL_UNITS],


    // is_fu_instr goes to the functional unit, 
    output  stage_reg_t                 is_fu_instr                 [FUNCTIONAL_UNITS],
    input   logic                       fu_ready                    [FUNCTIONAL_UNITS]
);

    logic           push            [FUNCTIONAL_UNITS];
    logic           pop             [FUNCTIONAL_UNITS];
    logic           full            [FUNCTIONAL_UNITS];
    logic           empty           [FUNCTIONAL_UNITS];

    stage_reg_t     in_rstation     [FUNCTIONAL_UNITS];
    stage_reg_t     out_rstation    [FUNCTIONAL_UNITS];

    // generate for (genvar i = 0; i < FUNCTIONAL_UNITS; i++) begin : arrays
    //     reservation_station #(
    //         .BROADCAST_WIDTH(BROADCAST_WIDTH),
    //         .DEPTH(DEPTH)
    //     ) rstation (
    //         .clk        (clk),
    //         .rst        (rst || flush),
    //         .data_i     (in_rstation[i]),
    //         .data_o     (out_rstation[i]),
    //         .push       (push[i]),
    //         .pop        (pop[i]),
    //         .full       (full[i]),
    //         .empty      (empty[i]),
    //         .forwarding_broadcast_data  (forwarding_broadcast_data),
    //         .forwarding_broadcast_addr  (forwarding_broadcast_addr),
    //         .forwarding_broadcast_valid (forwarding_broadcast_valid)
    //     );
    // end endgenerate

    reservation_station #(
        .BROADCAST_WIDTH(BROADCAST_WIDTH),
        .DEPTH(12)
    ) rstation_0 ( // int
        .clk        (clk),
        .rst        (rst || flush),
        .data_i     (in_rstation[0]),
        .data_o     (out_rstation[0]),
        .push       (push[0]),
        .pop        (pop[0]),
        .full       (full[0]),
        .empty      (empty[0]),
        .forwarding_broadcast_data  (forwarding_broadcast_data),
        .forwarding_broadcast_addr  (forwarding_broadcast_addr),
        .forwarding_broadcast_valid (forwarding_broadcast_valid)
    );
    reservation_station #(
        .BROADCAST_WIDTH(BROADCAST_WIDTH),
        .DEPTH(2)
    ) rstation_1 ( // mul
        .clk        (clk),
        .rst        (rst || flush),
        .data_i     (in_rstation[1]),
        .data_o     (out_rstation[1]),
        .push       (push[1]),
        .pop        (pop[1]),
        .full       (full[1]),
        .empty      (empty[1]),
        .forwarding_broadcast_data  (forwarding_broadcast_data),
        .forwarding_broadcast_addr  (forwarding_broadcast_addr),
        .forwarding_broadcast_valid (forwarding_broadcast_valid)
    );
    reservation_station #(
        .BROADCAST_WIDTH(BROADCAST_WIDTH),
        .DEPTH(2)
    ) rstation_2 ( // div
        .clk        (clk),
        .rst        (rst || flush),
        .data_i     (in_rstation[2]),
        .data_o     (out_rstation[2]),
        .push       (push[2]),
        .pop        (pop[2]),
        .full       (full[2]),
        .empty      (empty[2]),
        .forwarding_broadcast_data  (forwarding_broadcast_data),
        .forwarding_broadcast_addr  (forwarding_broadcast_addr),
        .forwarding_broadcast_valid (forwarding_broadcast_valid)
    );
    reservation_station #(
        .BROADCAST_WIDTH(BROADCAST_WIDTH),
        .DEPTH(6)
    ) rstation_3 ( // mem
        .clk        (clk),
        .rst        (rst || flush),
        .data_i     (in_rstation[3]),
        .data_o     (out_rstation[3]),
        .push       (push[3]),
        .pop        (pop[3]),
        .full       (full[3]),
        .empty      (empty[3]),
        .forwarding_broadcast_data  (forwarding_broadcast_data),
        .forwarding_broadcast_addr  (forwarding_broadcast_addr),
        .forwarding_broadcast_valid (forwarding_broadcast_valid)
    );
    
    always_comb begin
        for (integer i = 0; i < FUNCTIONAL_UNITS; i++) begin
            pop[i]                  =   !(rst || flush)
                                        && fu_ready[i] 
                                        && !empty[i]
                                        && out_rstation[i].valid
                                        && out_rstation[i].rs1_valid
                                        && out_rstation[i].rs2_valid;
            is_fu_instr[i]          = out_rstation[i];
            is_fu_instr[i].valid    = pop[i];
            is_dp_full[i]           = full[i];// && dp_is_valid[i];
            push[i]                 = !(rst || flush) && dp_is_valid[i];
            in_rstation[i]          = dp_is_instr[i];
        end
    end

    // // DO NOT SYNTHESIZE
    // logic [31:0] int_rs_size;
    // logic [31:0] int_rs_size_n;
    // always_comb begin
    //     if (rst || flush) begin
    //         int_rs_size_n = 'd0;
    //     end else if (push[0] && !pop[0]) begin
    //         int_rs_size_n = int_rs_size + 'd1;
    //     end else if (pop[0] && !push[0]) begin
    //         int_rs_size_n = int_rs_size - 'd1;
    //     end
    // end
    // always_ff @(posedge clk) begin
    //     int_rs_size <= int_rs_size_n;
    //     $display("ISSUE: int_reservation_station_size=%d",
    //         int_rs_size_n
    //     );
    // end
endmodule : s_issue