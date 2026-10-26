module fetch
(
    input   logic               clk,
    input   logic               rst,

    output  logic   [31:0]      dram_addr,
    output  logic               dram_read,
    input   logic               dram_ready,

    input   logic   [31:0]      dram_raddr,
    input   logic   [63:0]      dram_rdata,
    input   logic               dram_rvalid
); 

    logic   [31:0]      ufp_rdata;
    logic               ufp_resp;
    logic   [31:0]      ufp_addr;
    logic   [3:0]       ufp_rmask;

    // declare instruction cache
    icache icache (
        .*
    );

    logic   [31:0]  fifo_data_i;
    logic   [31:0]  fifo_data_o;
    logic           fifo_push;
    logic           fifo_pop;
    logic           fifo_full;
    logic           fifo_empty;

    fifo ififo (
        .*,
        .data_i(fifo_data_i),
        .data_o(fifo_data_o),
        .push(fifo_push),
        .pop(fifo_pop),
        .full(fifo_full),
        .empty(fifo_empty)
    );

    logic   [31:0]  pc;
    logic   [31:0]  pc_next;

    logic fetch;
    logic discard;

    assign fetch = (ufp_resp);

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

    // add to instruction queue
    always_ff @(posedge clk) begin
        if (rst) begin
            fifo_push       <= '0;
            fifo_pop        <= '0;
        end else begin
            if (ufp_resp && !discard && !fifo_full) begin
                fifo_data_i <= ufp_rdata;
                fifo_push   <= '1;
            end
        end      
    end

endmodule : fetch