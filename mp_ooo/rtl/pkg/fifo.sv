module fifo
#(
    parameter WIDTH = 32,
    parameter DEPTH = 8,
    parameter DEPTH_LOG2 = $clog2(DEPTH)
)
(
    input   logic                   clk,
    input   logic                   rst,

    input   logic   [WIDTH-1:0]     data_i,
    output  logic   [WIDTH-1:0]     data_o,

    input   logic                   push,   // adds to the queue
    input   logic                   pop,    // pops from the queue

    output  logic                   full,   // writes do nothing unless a read is concurrent
    output  logic                   empty   // reads do nothing unless a write is concurrent
);   
    logic   [WIDTH-1:0]         queue   [DEPTH];

    logic   [DEPTH_LOG2-1:0]    next_wr;
    logic   [DEPTH_LOG2-1:0]    next_re;

    logic [DEPTH_LOG2-1:0] next_wr_push;
    logic [DEPTH_LOG2-1:0] next_re_pop;
    assign next_wr_push = (next_wr == DEPTH_LOG2'(DEPTH - 1'd1)) ? '0 : DEPTH_LOG2'(next_wr + 1'd1);
    assign next_re_pop = (next_re == DEPTH_LOG2'(DEPTH - 1'd1)) ? '0 : DEPTH_LOG2'(next_re + 1'd1);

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
            full            <= '0;
            empty           <= 1'b1;
        end else begin
            data_o <= (push && empty) ? data_i : queue[next_re];
            if (push && pop) begin // if we are reading and writing (always valid)
                queue[next_wr]  <= data_i;
                data_o          <= (empty || next_re_pop == next_wr) ? data_i : queue[next_re_pop];
                // extra condition since queue will not be updated in time if the pointers are 1 away
                next_wr         <= next_wr_push;
                next_re         <= next_re_pop;
            end else if (pop && !empty) begin // if this is a valid read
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