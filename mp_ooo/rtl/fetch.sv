module s_fetch
import rv32im_types::*;
(
    input   logic               clk,
    input   logic               rst,

    output  logic   [31:0]      icache_addr,
    output  logic   [3:0]       icache_rmask,
    input   logic   [31:0]      icache_rdata,
    input   logic               icache_resp,

    output  logic   [63:0]      ififo_data_i,
    output  logic               ififo_push,
    input   logic               ififo_full
); 

    logic   [31:0]  pc;
    logic   [31:0]  pc_next;

    logic           fetch;
    logic           discard;
    logic   [63:0]  inst_packet;
    assign fetch        = icache_resp && !ififo_full;
    assign inst_packet  = {icache_rdata, pc};

    assign ififo_push   = (!rst && icache_resp && !discard && !ififo_full);
    assign ififo_data_i = inst_packet;

    // static
    always_comb begin
        pc_next = pc + 'd4;
    end

    // fetch instruction
    always_comb begin
        if (rst) begin
            icache_addr        = 32'haaaaa000;
            icache_rmask       = 4'b0000;
        end else begin
            icache_rmask       = 4'b1111;
            if (discard)
                icache_addr    = pc;
            else
                icache_addr    = (fetch) ? pc_next : pc;
        end
    end

    // discard signal for magic=0
    always_ff @(posedge clk) begin
        if (rst)
            discard <= '0;
        else if (icache_resp)
            discard <= '0;
    end

    // iterate pc
    always_ff @(posedge clk) begin
        // $display(
        //         "FETCH   : ififo_full=%b ufp_resp=%b addr=%h",
        //         ififo_full,
        //         ufp_resp,
        //         pc
        //     );
        if (rst)
            pc      <= 32'haaaaa000;
        else if (fetch)
            pc      <= pc_next;
    end

endmodule : s_fetch