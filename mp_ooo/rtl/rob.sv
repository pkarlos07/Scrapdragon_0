module rob
import rv32im_types::*;
#(
    parameter SIZE = 64,
    parameter BITS = $clog2(SIZE)
)
(
    input   logic           clk,
    input   logic           rst,
    input   logic           commit

    output  logic [(BITS-1):0] rob_idx;

);

    rob_entry               data [SIZE];
    

endmodule : rob