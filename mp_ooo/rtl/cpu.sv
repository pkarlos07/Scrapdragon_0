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

    parameter RESERVATION_DEPTH=8;
    parameter FUNCTIONAL_UNITS=4;
    parameter PRF_WPORTS=4;

    // ififo ports
    logic   [31:0]              ififo_data_i;
    logic   [31:0]              ififo_data_o;
    logic                       ififo_push;
    logic                       ififo_pop;
    logic                       ififo_full;
    logic                       ififo_empty;

    // prf ports
    logic   [(PRF_WPORTS-1):0]  prf_wmask;
    logic   [(PRF_BITS-1):0]    prf_rd_s    [PRF_WPORTS];
    logic   [31:0]              prf_rd_v    [PRF_WPORTS];   
    logic   [(PRF_BITS-1):0]    prf_rs1_s, prf_rs2_s;
    logic   [31:0]              prf_rs1_v, prf_rs2_v;
    logic                       prf_alloc;
    logic   [(PRF_BITS-1):0]    prf_new_paddr;
    logic                       prf_dealloc;
    logic   [(PRF_BITS-1):0]    prf_old_paddr;
    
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
        .SIZE(PRF_BITS),
        .WPORTS(PRF_WPORTS)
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

    logic [31:0]    forwarding_broadcast_data   [FUNCTIONAL_UNITS];
    logic [5:0]     forwarding_broadcast_addr   [FUNCTIONAL_UNITS];
    logic           is_dp_full                  [FUNCTIONAL_UNITS];
    logic           dp_is_valid                 [FUNCTIONAL_UNITS];
    stage_reg_t     dp_is_valid                 [FUNCTIONAL_UNITS];
    s_dispatch #(.BROADCAST_WIDTH(FUNCTIONAL_UNITS)) s_dispatch(
        .*
    );

    stage_reg_t     fu_stage                    [FUNCTIONAL_UNITS];
    logic           fu_ready                    [FUNCTIONAL_UNITS];
    s_issue #(.BROADCAST_WIDTH(FUNCTIONAL_UNITS), .DEPTH(RESERVATION_DEPTH)) s_issue(
        .*
    );
    
    // FUNCTIONAL UNITS
    
    // Index 0 (inst_type=INT): INT/BR

    // Index 1 (inst_type=MEM): MEM

    // Index 2 (inst_type=MUL): MUL

    // Index 3 (inst_type=DIV): DIV

    // WRITEBACK STAGE HERE

    // COMMIT STAGE HERE
    
endmodule : cpu