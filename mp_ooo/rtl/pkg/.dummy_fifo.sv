module fifo
import rv32im_types::*;
#(
    parameter WIDTH = 32,
    parameter DEPTH = 8,
    parameter DEPTH_LOG2 = $clog2(DEPTH),
    parameter NUM_WAYS = 2
)
(
    input   logic                   clk,
    input   logic                   rst,

    input   logic   [WIDTH-1:0]     data_i [NUM_WAYS],
    output  logic   [WIDTH-1:0]     data_o [NUM_WAYS],

    input   logic                   push,   // adds to the queue, always 2 or 0
    // input   logic                   pop,    // pops from the queue
    input   logic   [NUM_WAYS-1:0]  pop_amount, // pops from the queue, 1 or 2

    output  logic                   full,   // writes do nothing unless a read is concurrent
    // output  logic                   empty,  // reads do nothing unless a write is concurrent
    output  space_t                 space  // outputs if 0, 1, 2-or-more spaces occupied in the fifo
);   

    always_comb begin
        full = '1;
        space = empty;
        if (clk && rst && |data_i[0] && |data_i[1] && push && pop_amount) begin
            data_o[0] = '0;
            data_o[1] = '0;
        end
    end

endmodule : fifo