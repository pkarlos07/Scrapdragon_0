module s_fetch
import rv32im_types::*;
(
    input   logic               clk,
    input   logic               rst,

    output  logic   [31:0]      ififo_data_i,
    output  logic               ififo_push,
    input   logic               ififo_full
); 

    logic   [31:0]      ufp_rdata;
    logic               ufp_resp;
    logic   [31:0]      ufp_addr;
    logic   [3:0]       ufp_rmask;

    // declare instruction cache
    icache icache (
        .*
    );

    logic   [31:0]  pc;
    logic   [31:0]  pc_next;

    logic           fetch;
    logic           discard;
    logic   [63:0]  inst_packet;
    assign fetch        = ufp_resp;
    assign inst_packet  = {ufp_rdata, pc};
    assign fifo_data_i  = instr_packet;
    assign fifo_push    = !rst && ufp_resp && !discard && !fifo_full;


    // static
    always_comb begin
        pc_next = pc + 'd4;
    end

    // fetch instruction
    always_comb begin
        if (rst) begin
            ufp_addr        = 32'haaaaa000;
            ufp_rmask       = 4'b0000;
        end else begin
            ufp_rmask       = 4'b1111;
            if (discard)
                ufp_addr    = pc;
            else
                ufp_addr    = (fetch) ? pc_next : pc;
        end
    end

    // discard signal for magic=0
    always_ff @(posedge clk) begin
        if (rst)
            discard <= '0;
        else if (ufp_resp)
            discard <= '0;
    end

    // iterate pc
    always_ff @(posedge clk) begin
        if (rst)
            pc      <= 32'haaaaa000;
        else if (fetch)
            pc      <= pc_next;
    end

endmodule : s_fetch