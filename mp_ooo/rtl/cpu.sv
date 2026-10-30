module cpu
import rv32im_types::*;
(
    input   logic               clk,
    input   logic               rst,

    output  logic   [31:0]      dram_addr,
    output  logic               dram_read,
    output  logic               dram_write,
    output  logic   [63:0]      dram_wdata,
    input   logic               dram_ready,

    input   logic   [31:0]      dram_raddr,
    input   logic   [63:0]      dram_rdata,
    input   logic               dram_rvalid

);   

    logic   [31:0]  ififo_data_i;
    logic   [31:0]  ififo_data_o;
    logic           ififo_push;
    logic           ififo_pop;
    logic           ififo_full;
    logic           ififo_empty;

    assign dram_write = '0;
    assign dram_wdata = 'x;

    fifo  #(
        .WIDTH(65)
    ) ififo (
        .*,
        .data_i(ififo_data_i),
        .data_o(ififo_data_o),
        .push(ififo_push),
        .pop(ififo_pop),
        .full(ififo_full),
        .empty(ififo_empty)
    );


    
    s_fetch s_fetch(
        .*
    );

    s_decode s_decode(
        .*
    );

    s_dispatch s_dispatch(
        .*
    );

    // s_execute s_execute(
    //     .*
    // );

    // s_memory s_memory(
    //     .*
    // );

    // s_writeback s_writeback(
    //     .*
    // );


    
endmodule : cpu