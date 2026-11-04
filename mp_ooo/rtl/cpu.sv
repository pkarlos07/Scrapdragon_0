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

    // ififo ports
    logic   [31:0]              ififo_data_i;
    logic   [31:0]              ififo_data_o;
    logic                       ififo_push;
    logic                       ififo_pop;
    logic                       ififo_full;
    logic                       ififo_empty;

    // prf ports
    logic                       prf_we;
    logic                       prf_alloc;
    logic                       prf_dealloc;
    logic   [31:0]              prf_rd_v;
    logic   [(PRF_BITS-1):0]    prf_rs1_s, prf_rs2_s, prf_rd_s;
    logic   [(PRF_BITS-1):0]    prf_old_paddr;
    logic   [(PRF_BITS-1):0]    prf_new_paddr;
    logic   [31:0]              prf_rs1_v, prf_rs2_v;

    // raaft ports
    logic                       raaft_dp_we;
    logic                       raaft_cm_we;  
    logic   [4:0]               raaft_dp_rd_addr;
    logic   [(PRF_BITS-1):0]    raaft_new_paddr;
    logic   [4:0]               raaft_rs1_addr, raaft_rs2_addr;
    logic   [(PRF_BITS-1):0]    raaft_rs1_paddr, raaft_rs2_paddr;
    logic                       raaft_rs1_valid, raaft_rs2_valid;
    logic   [4:0]               raaft_cm_rd_addr;
    logic   [(PRF_BITS-1):0]    raaft_new_aaddr;

    assign dram_write = '0;
    assign dram_wdata = 'x;

    fifo  #(
        .WIDTH(64),
        .DEPTH(8)
    ) ififo (
        .*,
        .data_i(ififo_data_i),
        .data_o(ififo_data_o),
        .push(ififo_push),
        .pop(ififo_pop),
        .full(ififo_full),
        .empty(ififo_empty)
    );

    prf #(
        .SIZE(PRF_BITS)
    ) prf (
        .*,
        .alloc(prf_alloc),
        .dealloc(prf_dealloc),
        .rd_v(prf_rd_v),
        .rs1_s(prf_rs1_s),
        .rs2_s(prf_rs2_s),
        .old_paddr(prf_old_paddr),
        .new_paddr(prf_new_paddr),
        .rs1_v(prf_rs1_v),
        .rs2_v(prf_rs2_v)
    );

    raaft raaft(
        .*,
        .dp_rd_addr(raaft_dp_rd_addr),
        .new_paddr(raaft_new_paddr),
        .rs1_addr(raaft_rs1_addr),
        .rs2_addr(raaft_rs2_addr),
        .rs1_paddr(raaft_rs1_paddr),
        .rs2_paddr(raaft_rs2_paddr),
        .rs1_valid(raaft_rs1_valid),
        .rs2_valid(raaft_rs2_valid),
        .cm_rd_addr(raaft_cm_rd_addr),
        .new_aaddr(raaft_new_aaddr)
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