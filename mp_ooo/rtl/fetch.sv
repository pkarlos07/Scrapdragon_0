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
    input   logic   [(RISZE-1):0]   icache_rdata,
    input   logic                   icache_resp,

    output  logic   [64:0]          ififo_data_i    [NUM_WAYS],
    output  logic                   ififo_push,
    input   space_t                 ififo_space,
    input   logic                   br_fetch,
    input   logic                   br_prediction,
    input   logic   [31:0]          br_fetch_addr
); 

    // TODO: N-WAY PARAMETERIZE ME

    logic   [31:0]  pc;
    logic   [31:0]  pc_next;

    logic           fetch;
    logic   [64:0]  inst_packet;

    logic           stale_fetch;

    assign fetch        = (icache_resp) && !ififo_full && !stale_fetch;
    assign inst_packet  = {br_prediction, icache_rdata, pc};

    assign ififo_push   = (!rst && icache_resp && !ififo_full && !flush && !stale_fetch);
    assign ififo_data_i = inst_packet;

    // static
    always_comb begin
        pc_next = (br_fetch) ? br_fetch_addr : (pc + 'd4);
    end

    // fetch instruction
    always_comb begin
        if (rst) begin
            icache_addr        = 32'haaaaa000;
            icache_rmask       = 4'b0000;
        end else begin
            icache_rmask       = 4'b1111;
            icache_addr    = (fetch || br_fetch) ? pc_next : pc;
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
            pc      <= 32'haaaaa000;
        else if (fetch || br_fetch)
            pc      <= pc_next;
    end

    // a flush during a pending fetch still needs 
    //      to wait for the stale fetch before reading the next pc
    always_ff @(posedge clk) begin
        if (rst) begin
            stale_fetch <= '0;
        end else begin
            if (flush) begin
                stale_fetch <= '1;
            end else if (stale_fetch && icache_resp) begin
                stale_fetch <= '0;
            end
        end
    end

endmodule : s_fetch