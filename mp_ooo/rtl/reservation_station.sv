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

    input   stage_reg_t     data_i,
    output  stage_reg_t     data_o

    input   logic                   push,   // adds to the queue
    input   logic                   pop,    // pops from the queue

    output  logic                   full,   // writes do nothing unless a read is concurrent
    output  logic                   empty,  // reads do nothing unless a write is concurrent

    input   logic [31:0]    forwarding_broadcast_data [BROADCAST_WIDTH],
    input   logic [5:0]     forwarding_broadcast_addr [BROADCAST_WIDTH],
);
    logic stage_reg_t   queue   [DEPTH];

    logic [DEPTH_LOG2-1:0] next_wr;
    logic [DEPTH_LOG2-1:0] next_re;

    logic [DEPTH_LOG2-1:0] next_wr_push;
    logic [DEPTH_LOG2-1:0] next_re_pop;
    assign next_wr_push = (next_wr == DEPTH-1) ? '0 : next_wr + 'd1;
    assign next_re_pop = (next_re == DEPTH-1) ? '0 : next_re + 'd1;

    always_ff @(posedge clk) begin
        if (rst) begin
            next_wr         <= '0;
            next_re         <= '0;
            //data_o          <= '0;
            for (integer i = 0; i < DEPTH; i++) begin
                queue[i]    <= '0;
            end
            full            <= '0;
            empty           <= 1'b1;
        end else begin
            //data_o <= (push && empty) ? data_i : queue[next_re];
            if (push && pop) begin // if we are reading and writing (always valid)
                queue[next_wr]  <= data_i;
                //data_o          <= (empty || next_re_pop == next_wr) ? data_i : queue[next_re_pop];
                // extra condition since queue will not be updated in time if the pointers are 1 away
                next_wr         <= next_wr_push;
                next_re         <= next_re_pop;
            end else if (pop && !empty) begin // if this is a valid read
                //data_o          <= queue[next_re_pop];
                queue[next_re_pop] <= '0;
                if (next_re_pop == next_wr) begin
                    // if we are about to get pointer collision, mark for no reads until a write
                    empty       <= 1'b1;
                end
                full            <= '0; // never full after a read
                next_re         <= next_re_pop;
            end else if (push && !full) begin // if this is a valid write
                queue[next_wr]  <= data_i;
                if (next_wr_push == next_re) begin 
                    // if we are about to get pointer collision, mark for no writes until a read
                    full        <= 1'b1;
                end
                empty           <= '0; // never empty after a write
                next_wr         <= next_wr_push;
            end


            // now we do the broadcast checking - this is why this is a separate module from regular FIFOs
            for (integer j=0; j<DEPTH; j++) begin
                for (integer i=0; i<BROADCAST_WIDTH; i++) begin // rs1 hazard checking
                    if (!queue[j].rs1_valid && (queue[j].rs1_addr == forwarding_broadcast_addr[i])) begin
                        queue[j].rs1_v <= forwarding_broadcast_data[i];
                        queue[j].rs1_valid <= 1'b1;
                    end
                    if (!queue[j].rs2_valid && (queue[j].rs2_addr == forwarding_broadcast_addr[i])) begin
                        queue[j].rs2_v <= forwarding_broadcast_data[i];
                        queue[j].rs2_valid <= 1'b1;
                    end
                end
            end
        end
    end

    // COMBINATIONALLY OUTPUT THE FIRST VALID INSTRUCTION
    always_comb begin
        data_o = queue[0];
        for (integer j=(DEPTH-1); j>=0; j++) begin
            // since unallocated entries are set to all 0s, we can assert the valid bit without comparing pointers
            if (queue[j].rs1_valid && queue[j].rs2_valid) begin
                data_o = queue[j];
            end
        end
    end

endmodule : reservation_station