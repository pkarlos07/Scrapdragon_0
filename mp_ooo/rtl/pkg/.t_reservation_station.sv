module reservation_station // this is a modified FIFO
import rv32im_types::*;
#(
    parameter DEPTH = 8,
    parameter DEPTH_LOG2 = $clog2(DEPTH),
    parameter BROADCAST_WIDTH = 4
)
(
    input   logic               clk,
    input   logic               rst,

    input   stage_reg_t         data_i,
    output  stage_reg_t         data_o,

    input   logic               push,   // adds to the queue
    input   logic               pop,    // pops from the queue

    output  logic               full,   // writes do nothing unless a read is concurrent
    output  logic               empty,  // reads do nothing unless a write is concurrent

    input   logic   [31:0]      forwarding_broadcast_data [BROADCAST_WIDTH],
    input   logic   [4:0]       forwarding_broadcast_addr [BROADCAST_WIDTH]
);

    // from brady:  this rewrite needed a rewrite, would ignore old instructions
    stage_reg_t   queue   [DEPTH];

    logic   [(DEPTH-1):0]   occupied;

    logic   [DEPTH_LOG2-1:0] free_idx;
    logic   [DEPTH_LOG2-1:0] issue_idx;

    logic   free_found;
    logic   issue_found;

    always_comb begin
        free_found  = 1'b0;
        issue_found = 1'b0;
        free_idx    = '0;
        issue_idx   = '0;
        data_o      = '0;

        for (integer j = 0; j < DEPTH; j++) begin
            if (!occupied[j]) begin
                free_found = 1'b1;
                free_idx   = DEPTH_LOG2'(j);
                break;
            end
        end
        for (integer j = 0; j < DEPTH; j++) begin
            if (occupied[j] &&
                queue[j].valid &&
                queue[j].rs1_valid &&
                queue[j].rs2_valid) begin

                issue_found = 1'b1;
                issue_idx   = DEPTH_LOG2'(j);
                data_o      = queue[j];
                break;
            end
        end
    end

    assign full  = !free_found;
    assign empty = (occupied == '0);

    always_ff @(posedge clk) begin
        if (rst) begin
            occupied <= '0;

            for (integer j = 0; j < DEPTH; j++) begin
                queue[j] <= '0;
            end
        end else begin
            for (integer j = 0; j < DEPTH; j++) begin
                if (occupied[j]) begin
                    for (integer i = 0; i < BROADCAST_WIDTH; i++) begin
                        if (!queue[j].rs1_valid &&
                            queue[j].rs1_addr ==
                                forwarding_broadcast_addr[i]) begin
                            queue[j].rs1_v <= forwarding_broadcast_data[i];
                            queue[j].rs1_valid <= 1'b1;
                        end

                        if (!queue[j].rs2_valid &&
                            queue[j].rs2_addr ==
                                forwarding_broadcast_addr[i]) begin
                            queue[j].rs2_v <= forwarding_broadcast_data[i];
                            queue[j].rs2_valid <= 1'b1;
                        end
                    end
                end
            end

            // Remove exactly the instruction presented on data_o.
            if (pop && issue_found) begin
                occupied[issue_idx] <= 1'b0;
                queue[issue_idx]    <= '0;
            end

            // Insert only into a currently free slot.
            if (push && free_found) begin
                occupied[free_idx] <= 1'b1;
                queue[free_idx]    <= data_i;

                // Capture broadcasts arriving on the insertion edge.
                for (integer i = 0; i < BROADCAST_WIDTH; i++) begin
                    if (!data_i.rs1_valid &&
                        data_i.rs1_addr ==
                            forwarding_broadcast_addr[i]) begin
                        queue[free_idx].rs1_v <= forwarding_broadcast_data[i];
                        queue[free_idx].rs1_valid <= 1'b1;
                    end

                    if (!data_i.rs2_valid &&
                        data_i.rs2_addr ==
                            forwarding_broadcast_addr[i]) begin
                        queue[free_idx].rs2_v <= forwarding_broadcast_data[i];
                        queue[free_idx].rs2_valid <= 1'b1;
                    end
                end
            end
        end
    end

endmodule : reservation_station