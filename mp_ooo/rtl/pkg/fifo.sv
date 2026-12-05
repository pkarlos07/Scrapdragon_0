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

    input   logic   [NUM_WAYS-1:0]  push,   // how many adds should be given to the queue
    // input   logic                   pop,    // pops from the queue
    input   logic   [NUM_WAYS-1:0]  pop_amount, // pops from the queue, 1 or 2

    output  space_t                 full_space,   // writes do nothing unless a read is concurrent
    // output  logic                   empty,  // reads do nothing unless a write is concurrent
    output  space_t                 empty_space  // outputs if 0, 1, 2-or-more spaces occupied in the fifo
);   
    logic   [WIDTH-1:0]         queue   [DEPTH];
    //logic                       at_capacity;
    //logic   [NUM_WAYS-1:0]      true_pop_count;

    // logic [DEPTH_LOG2-1:0] next_wr_push;
    // logic [DEPTH_LOG2-1:0] next_re_pop;
    // logic [DEPTH_LOG2-1:0] next_next_re_pop;
    // assign next_wr_push = (next_wr == DEPTH_LOG2'(DEPTH - 1'd2)) ? '0 : DEPTH_LOG2'(next_wr + 1'd2);
    // assign next_re_pop = (next_re == DEPTH_LOG2'(DEPTH - 1'd1)) ? '0 : DEPTH_LOG2'(next_re + 1'd1);
    // assign next_next_re_pop = (next_re == DEPTH_LOG2'(DEPTH - 1'd2)) ? '0 : DEPTH_LOG2'(next_re + 1'd2);

    logic   [(DEPTH_LOG2-1):0]    wr_ptr;                           // Points to next entry to commit
    logic   [(DEPTH_LOG2-1):0]    re_ptr;                           // Points to next avaliable
    logic   [(DEPTH_LOG2-1):0]    next_wr_ptr   [NUM_WAYS+1];   // head_ptr+0 = next_head_ptr[0], head_ptr+1 = next_head_ptr[1], etc
    logic   [(DEPTH_LOG2-1):0]    next_re_ptr   [NUM_WAYS+1];   // same as above (most entries get optimized out)
    
    always_comb begin
        next_wr_ptr[0] = wr_ptr;
        next_re_ptr[0] = re_ptr;
        for (integer unsigned i = 1; i < unsigned'(NUM_WAYS+1); i++) begin
            next_wr_ptr[i] = (next_wr_ptr[i - 1] == DEPTH_LOG2'(DEPTH - 1'd1))
                     ? '0 : next_wr_ptr[i -1] + 1'b1;
            next_re_ptr[i] = (next_re_ptr[i - 1] == DEPTH_LOG2'(DEPTH - 1'd1))
                     ? '0 : next_re_ptr[i -1] + 1'b1;
        end
    end

    always_comb begin
        // full_space = at_capacity || (next_wr_ptr[1] == re_ptr);
        // Determine if fifo has space for 0,1,2 instr left
        // if (wr_ptr == re_ptr && at_capacity) begin
        //     full_space = full;
        // end else if (next_wr_ptr[1] == re_ptr) begin
        //     full_space = one_left;
        // end else begin
        //     full_space = two_or_more; 
        // end
        unique case (re_ptr)
            next_wr_ptr[1]:   full_space = full;
            next_wr_ptr[2]:   full_space = one_left;
            default:          full_space = two_or_more;
        endcase

        // // Determine if fifo has 0,1,2 instr in it
        // if  (wr_ptr == re_ptr && !at_capacity) begin
        //     space = empty;
        // end else if (next_re_ptr[1] == wr_ptr) begin
        //     space = one_left;
        // end else begin
        //     space = two_or_more;
        // end
        unique case (wr_ptr)
            next_re_ptr[0]:   empty_space = empty;
            next_re_ptr[1]:   empty_space = one_left;
            default:          empty_space = two_or_more;
        endcase

        //true_pop_count = pop_amount;
        // if (empty_space == empty)
        //     true_pop_count = '0;
        // else if (empty_space == one_left && pop_amount != '0)
        //     true_pop_count = NUM_WAYS'(1);\

        data_o[0] = queue[next_re_ptr[0]];
        data_o[1] = queue[next_re_ptr[1]];
    end

    always_ff @(posedge clk) begin
        // $display(
        //         "IFIFO   : wr_ptr=%h re_ptr=%h push=%2b pop=%2b empty_space=%2b",
        //         wr_ptr,
        //         re_ptr,
        //         push,
        //         pop_amount,
        //         empty_space
        //     );
        if (rst) begin
            for (integer i = 0; i < DEPTH; i++) begin
                queue[i]    <= '0;
            end
            wr_ptr          <= '0;
            re_ptr          <= '0;
            // at_capacity     <= '0;
        end else begin
            re_ptr <= next_re_ptr[pop_amount];
            wr_ptr <= next_wr_ptr[push];
            for (integer unsigned i = 0; i < NUM_WAYS; i++) begin
                if (NUM_WAYS'(i) < push) begin
                    queue[next_wr_ptr[i]] <= data_i[i];
                end
            end
                

            // if (push == NUM_WAYS'(2) && ((full_space != full && full_space != one_left)||
            //             pop_amount == NUM_WAYS'(2) ||
            //             (!at_capacity && pop_amount == NUM_WAYS'(1)))) begin
            //     for (integer unsigned i = 0; i < NUM_WAYS; i++) begin
            //         if (NUM_WAYS'(i) < push) begin
            //             queue[next_wr_ptr[i]] <= data_i[i];
            //         end
            //     end

            //     wr_ptr      <= next_wr_ptr[NUM_WAYS];
            //     //at_capacity <= (next_wr_ptr[NUM_WAYS] == next_re_ptr[pop_amount]);
            // end else if (push == NUM_WAYS'(1) && (full_space != full) ||
            //                             pop_amount == NUM_WAYS'(1)) begin 
            //     for (integer unsigned i = 0; i < NUM_WAYS; i++) begin
            //         if (NUM_WAYS'(i) < push) begin
            //             queue[next_wr_ptr[i]] <= data_i[i];
            //         end
            //     end

            //     wr_ptr      <= next_wr_ptr[push + 1'b1];
            //     //at_capacity <= (next_wr_ptr[push + 1'b1] == next_re_ptr[pop_amount]);
            // end else if (pop_amount != '0) begin
            //     //at_capacity <= 1'b0;
            // end
        end
    end

endmodule : fifo