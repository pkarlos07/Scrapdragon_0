module s_fetch
import rv32im_types::*;
#(
    parameter NUM_WAYS = 2,
    parameter RSIZE = 32 * NUM_WAYS // read size from rdata given NUM_WAYS
)
(
    input   logic                   clk,
    input   logic                   rst, flush,

    output  logic   [31:0]          icache_addr,
    output  logic   [3:0]           icache_rmask,
    input   logic   [(RSIZE-1):0]   icache_rdata,
    input   logic                   icache_resp,

    output  logic   [64:0]          ififo_data_i    [NUM_WAYS],
    output  logic                   ififo_push,
    input   logic                   ififo_full,
    input   space_t                 ififo_space,
    input   logic                   br_fetch,
    input   logic                   br_prediction,
    input   logic   [31:0]          br_fetch_addr
); 

    localparam logic [31:0] RESET_PC    = 32'haaaaa000;

    logic   [31:0]  pc;
    logic   [31:0]  pc_next;

    logic           fetch;

    logic           stale_fetch;

    assign fetch        = (icache_resp) && !ififo_full && !stale_fetch;
    assign ififo_push   = (!rst && icache_resp && !ififo_full && !flush && !stale_fetch);

    always_comb begin
        for (integer unsigned w = 0; w < NUM_WAYS; w++) begin
            ififo_data_i[w] = {
                br_prediction,
                icache_rdata[32*w +: 32],
                (pc + 32'd4 * w)
            };
        end
    end

    // static
    always_comb begin
        pc_next     = pc;
        if (br_fetch)
            pc_next = br_fetch_addr;
        else if (ififo_push)
            pc_next = pc + (4 * NUM_WAYS);
    end

    // fetch instruction
    always_comb begin
        if (rst) begin
            icache_addr     = RESET_PC;
            icache_rmask    = 4'b0000;
        end else begin
            icache_rmask    = 4'b1111;
            icache_addr     = (fetch || br_fetch) ? pc_next : pc;
        end
    end


    // iterate pc
    always_ff @(posedge clk) begin
        // $display(
        //         "FETCH   : flush=%b fetch=%b br_fetch=%b addr=%h br_fetch_addr=%h icache_rdata=%h icache_addr=%h icache_resp=%b ififo_full=%b",
        //         flush,
        //         fetch,
        //         br_fetch,
        //         pc,
        //         br_fetch_addr,
        //         icache_rdata,
        //         icache_addr,
        //         icache_resp,
        //         ififo_full
        //     );
        if (rst)
            pc      <= RESET_PC;
        else if (fetch || br_fetch)
            pc      <= pc_next;
    end

    // a flush during a pending fetch still needs 
    //      to wait for the stale fetch before reading the next pc
    always_ff @(posedge clk) begin
        if (rst) begin
            stale_fetch <= '0;
        end else if (flush) begin
            stale_fetch <= !icache_resp;
        end else if (icache_resp) begin
            stale_fetch <= '0;
        end
    end

endmodule : s_fetch