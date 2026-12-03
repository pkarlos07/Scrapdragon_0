module fifo
#(
    parameter WIDTH = 32,
    parameter DEPTH = 8,
    parameter DEPTH_LOG2 = $clog2(DEPTH)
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
    output  space_t                 space,  // outputs if 0, 1, 2-or-more spaces occupied in the fifo
);   
    logic   [WIDTH-1:0]         queue   [DEPTH];

    logic   [DEPTH_LOG2-1:0]    next_wr;
    logic   [DEPTH_LOG2-1:0]    next_re;

    logic [DEPTH_LOG2-1:0] next_wr_push;
    logic [DEPTH_LOG2-1:0] next_re_pop;
    logic [DEPTH_LOG2-1:0] next_next_re_pop;
    assign next_wr_push = (next_wr == DEPTH_LOG2'(DEPTH - 1'd2)) ? '0 : DEPTH_LOG2'(next_wr + 1'd2);
    assign next_re_pop = (next_re == DEPTH_LOG2'(DEPTH - 1'd1)) ? '0 : DEPTH_LOG2'(next_re + 1'd1);
    assign next_next_re_pop = (next_re == DEPTH_LOG2'(DEPTH - 1'd2)) ? '0 : DEPTH_LOG2'(next_re + 1'd2);

    logic   [(DEPTH_LOG2-1):0]    wr_ptr;                           // Points to next entry to commit
    logic   [(DEPTH_LOG2-1):0]    re_ptr;                           // Points to next avaliable
    logic   [(DEPTH_LOG2-1):0]    next_wr_ptr   [NUM_WAYS+1];   // head_ptr+0 = next_head_ptr[0], head_ptr+1 = next_head_ptr[1], etc
    logic   [(DEPTH_LOG2-1):0]    next_re_ptr   [NUM_WAYS+1];   // same as above (most entries get optimized out)
    
    always_comb begin
        next_wr_ptr[0] = wr_ptr;
        next_re_ptr[0] = re_ptr;
        for (integer unsigned i = 1; i < unsigned'(NUM_WAYS+1); i++) begin
            next_wr_ptr[i] = (next_wr_ptr[i - 1] == DEPTH_LOG2'(DEPTH - 1'd1))
                     ? '0 : wr_ptr + DEPTH_LOG2'(i);
            next_re_ptr[i] = (next_re_ptr[i - 1] == DEPTH_LOG2'(DEPTH - 1'd1))
                     ? '0 : re_ptr + DEPTH_LOG2'(i);
        end
    end

    always_comb begin
        if(next_re_ptr[0] == wr_ptr) begin
            space = empty;
        end else if (next_re_ptr[1] == 0) begin
            space = one_left;
        end else begin
            space = two_or_more;
        end
    end

    always_ff @(posedge clk) begin
        // $display(
        //         "IFIFO   : next_wr=%h next_re=%h push=%b pop=%b",
        //         next_wr,
        //         next_re,
        //         push,
        //         pop
        //     );
        if (rst) begin
            next_wr         <= '0;
            next_re         <= '0;
            data_o          <= '0;
            for (integer i = 0; i < DEPTH; i++) begin
                queue[i]    <= '0;
            end
            full            <= 1'b0;
            space           <= empty;    
        end else begin
            // TODO: Double width of if statement: for 1 or 2 push/pop
            // Translation of old fifo statement
            if (push && space == empty) begin
                for (integer i = 0; i < NUM_WAYS; i++) begin
                    data_o [i] <= data_i [i];
                end
            end else if (push && space == one_left) begin
                data_o [0] = queue[re_ptr];
                data_o [1] = data_i [0];
                queue[wr_ptr] = data_i [0];
                wr_ptr = next_wr_ptr [1];
            end else begin
                
            end
            // if we are reading and writing (always valid): Separate statements for reading 1 or 2
            if (push && pop_amount != '0) begin
                // Pushing: Always push 2 no matter what, then have ifs on popping
                for (integer i = 0; i < NUM_WAYS; i++) begin
                    queue[next_wr + i] <= data_i[i];
                end
                if (push && pop_amount == one_left) begin // if we are reading and writing (always valid)
                    if (space == empty || next_re_pop == next_wr) begin
                        data_o [0] <= data_i [0];
                        next_re <= next_wr;
                    end else begin
                        data_o [0] <= queue[next_re_pop];
                        next_re <= next_re_pop;
                    end
                end else if (push && pop_amount == two_or_more) begin
                    if (space == empty || next_re_pop == next_wr) begin
                        for (integer i = 0; i < NUM_WAYS; i++) begin
                            data_o[i] <= data_i[i];
                        end
                        next_re <= next_re_pop;
                    end else if (space == one_left || next_next_re_pop == next_wr) begin  
                        data_o [0] <= queue[next_re_pop];
                        data_o [1] <= data_i[0];
                    end

                    data_o          <= (empty || next_re_pop == next_wr) ? data_i : queue[next_re_pop];
                    // extra condition since queue will not be updated in time if the pointers are 1 away
                    next_re         <= next_next_re_pop;
                end 
                next_wr         <= next_wr_push;
            end else if (pop_amount != 0 && space != empty) begin // if this is a valid read
                if (pop_amount == 1'd1) begin
                    
                end
                data_o          <= queue[next_re_pop];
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
        end
    end

endmodule : fifo