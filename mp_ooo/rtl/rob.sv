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
    logic   [(BITS-1):0]    head_ptr, tail_ptr;
    logic                   full, empty;
    
    always_ff @(posedge clk) begin
        if (rst) begin
            head_ptr    <= '0;
            tail_ptr    <= '0;
        end else begin
            if (!full) begin
                p_addr          <= tail_ptr;
                tail_ptr        <= (tail_ptr + '1) % SIZE;
            end
            if (dealloc && !empty) begin
                head_ptr        <= (head_ptr + '1) % SIZE;
            end
        end
    end

endmodule : rob