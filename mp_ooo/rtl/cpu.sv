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

    parameter RESERVATION_DEPTH = 8;
    parameter FUNCTIONAL_UNITS = 4;
    parameter PRF_WPORTS = FUNCTIONAL_UNITS; // add one for LSQ
    parameter ROB_WPORTS = FUNCTIONAL_UNITS + 1;
    parameter NUM_WAYS = 2;

    // icache ports
    logic   [31:0]              icache_addr;
    logic   [3:0]               icache_rmask;
    logic   [(NUM_WAYS*32-1):0] icache_rdata;
    logic                       icache_resp;
    logic                       icache_crosses_boundary;
    logic   [31:0]              icache_dram_addr;
    logic                       icache_dram_read;
    logic   [255:0]             icache_dram_rdata;
    logic                       icache_dram_rvalid;
    logic                       icache_dram_ready;

    // dcache ports
    logic   [31:0]              dcache_addr;
    logic   [3:0]               dcache_rmask;
    logic   [3:0]               dcache_wmask;
    logic   [31:0]              dcache_rdata;
    logic   [31:0]              dcache_wdata;
    logic                       dcache_resp;
    logic   [31:0]              dcache_dram_addr;
    logic                       dcache_dram_read;
    logic   [255:0]             dcache_dram_rdata;
    logic                       dcache_dram_rvalid;
    logic                       dcache_dram_write;
    logic   [255:0]             dcache_dram_wdata;
    logic                       dcache_dram_ready;

    // ififo ports
    ififo_packet_t              ififo_data_i            [NUM_WAYS];
    ififo_packet_t              ififo_data_o            [NUM_WAYS];
    logic   [NUM_WAYS-1:0]      ififo_push;
    logic   [NUM_WAYS-1:0]      ififo_pop_amount;
    space_t                     ififo_space;
    space_t                     ififo_full;

    // prf ports
    logic                       prf_wmask               [PRF_WPORTS];
    logic   [(PRF_BITS-1):0]    prf_rd_s                [PRF_WPORTS];
    logic   [31:0]              prf_rd_v                [PRF_WPORTS];   
    logic   [(PRF_BITS-1):0]    prf_rs1_s               [NUM_WAYS];
    logic   [(PRF_BITS-1):0]    prf_rs2_s               [NUM_WAYS];
    logic   [31:0]              prf_rs1_v               [NUM_WAYS];
    logic   [31:0]              prf_rs2_v               [NUM_WAYS];
    logic                       prf_rs1_valid           [NUM_WAYS];
    logic                       prf_rs2_valid           [NUM_WAYS];
    logic                       prf_alloc               [NUM_WAYS];
    logic   [(PRF_BITS-1):0]    prf_new_paddr           [NUM_WAYS];
    logic                       prf_dealloc             [COMMIT_WIDTH];
    logic   [(PRF_BITS-1):0]    prf_old_paddr           [COMMIT_WIDTH];
    logic   [(PRF_BITS-1):0]    prf_aaddr_validate      [COMMIT_WIDTH];
    space_t                     prf_space;
    
    // raaft ports
    logic                       raaft_dp_we             [NUM_WAYS];
    logic   [4:0]               raaft_dp_rd_addr        [NUM_WAYS];
    logic   [(PRF_BITS-1):0]    raaft_new_paddr         [NUM_WAYS];
    logic   [4:0]               raaft_rs1_addr          [NUM_WAYS];
    logic   [4:0]               raaft_rs2_addr          [NUM_WAYS];
    logic   [(PRF_BITS-1):0]    raaft_rs1_paddr         [NUM_WAYS];
    logic   [(PRF_BITS-1):0]    raaft_rs2_paddr         [NUM_WAYS];
    logic   [4:0]               raaft_cm_rd_addr        [COMMIT_WIDTH];
    logic   [(PRF_BITS-1):0]    raaft_new_aaddr         [COMMIT_WIDTH];
    logic   [(PRF_BITS-1):0]    raaft_old_paddr         [COMMIT_WIDTH];
    logic                       raaft_cm_we             [COMMIT_WIDTH];

    // rob ports
    logic   [COMMIT_BITS:0]     rob_commit;
    logic                       rob_create_entry        [NUM_WAYS];
    rob_entry                   dp_rob_entry            [NUM_WAYS];
    rob_entry                   cm_rob_entry            [COMMIT_WIDTH];
    logic   [(ROB_BITS-1):0]    rob_idx                 [NUM_WAYS];
    space_t                     rob_space;
    logic                       rob_empty;
    logic   [(ROB_BITS-1):0]    wb_rob_idx              [ROB_WPORTS];
    logic                       wb_rob_done             [ROB_WPORTS];
    logic   [31:0]              wb_rob_branch_target    [ROB_WPORTS];
    logic                       wb_rob_branch_taken     [ROB_WPORTS];
    logic   [(ROB_BITS-1):0]    mem_rob_idx;
    rob_entry                   mem_rob_entry;
    logic   [(ROB_BITS-1):0]    rob_head_ptr;

    // lsq ports
    space_t                     lsq_space;
    logic   [(LSQ_BITS-1):0]    lsq_idx                 [NUM_WAYS];
    lsq_entry                   dp_lsq_entry            [NUM_WAYS];
    logic                       create_lsq_entry        [NUM_WAYS];
    logic   [COMMIT_BITS:0]     lsq_commit;
    logic   [(LSQ_BITS-1):0]    lsq_commit_idx          [COMMIT_WIDTH]; 
    logic   [(LSQ_BITS-1):0]    mem_lsq_idx;
    lsq_entry                   mem_lsq_entry;
    logic                       mem_lsq_edit;
    lsq_entry                   lsq_wb_entry;
    logic                       wb_lsq_valid;
    logic   [LSQ_BITS-1:0]      lsq_flush_tail;
    
    // decode ports
    stage_reg_t                 id_dp_instr             [NUM_WAYS];

    // dispatch ports
    logic                       is_dp_full              [FUNCTIONAL_UNITS];
    logic                       dp_is_valid             [FUNCTIONAL_UNITS];
    stage_reg_t                 dp_is_instr             [FUNCTIONAL_UNITS];
    space_t                     dispatch_stall;

    // issue ports
    logic   [31:0]              forwarding_broadcast_data   [FUNCTIONAL_UNITS];
    logic   [(PRF_BITS-1):0]    forwarding_broadcast_addr   [FUNCTIONAL_UNITS];
    stage_reg_t                 is_fu_instr                 [FUNCTIONAL_UNITS];
    logic                       fu_ready                    [FUNCTIONAL_UNITS];

    // functional unit ports
    stage_reg_t                 fu_wb_instr             [FUNCTIONAL_UNITS];

    // writeback ports
    rvfi_t                      wb_rvfi                 [ROB_WPORTS];

    // branch signals
    logic   flush, br_fetch, br_valid, cm_br_taken;
    logic               br_prediction   [NUM_WAYS];
    logic   [31:0]      pc_cur          [NUM_WAYS];
    pht_entry_t         pred_pht        [NUM_WAYS];
    logic   [31:0]      br_fetch_addr, cm_br_target;
    // logic   [31:0]      br_pc; // not currently used for gshare
    pht_entry_t         cm_pht_old;

    // --- CPU Modules ---

    // External data structures
    // caches, tables, fifos

    // instruction cache
    icache  #(
        .SUP_WAYS(NUM_WAYS)
    ) icache (
        .*,
        .ufp_addr(icache_addr),
        .ufp_rmask(icache_rmask),
        .ufp_rdata(icache_rdata),
        .ufp_resp(icache_resp),
        .ufp_crosses_boundary(icache_crosses_boundary),

        .dram_addr(icache_dram_addr),
        .dram_read(icache_dram_read),
        .dram_ready(icache_dram_ready),
        .dram_rdata(icache_dram_rdata),
        .dram_rvalid(icache_dram_rvalid)
    );

    // data cache
    dcache dcache (
        .*,
        .ufp_addr(dcache_addr),
        .ufp_rmask(dcache_rmask),
        .ufp_wmask(dcache_wmask),
        .ufp_rdata(dcache_rdata),
        .ufp_wdata(dcache_wdata),
        .ufp_resp(dcache_resp),

        .dram_addr(dcache_dram_addr),
        .dram_read(dcache_dram_read),
        .dram_rdata(dcache_dram_rdata),
        .dram_rvalid(dcache_dram_rvalid),
        .dram_write(dcache_dram_write),
        .dram_wdata(dcache_dram_wdata),
        .dram_ready(dcache_dram_ready)
    );

    // cache arbiter
    cache_arbiter cache_arbiter(
        .*,
        .icache_addr(icache_dram_addr),
        .icache_read(icache_dram_read),
        .icache_rdata(icache_dram_rdata),
        .icache_rvalid(icache_dram_rvalid),
        .icache_ready(icache_dram_ready),

        .dcache_addr(dcache_dram_addr),
        .dcache_read(dcache_dram_read),
        .dcache_write(dcache_dram_write),
        .dcache_wdata(dcache_dram_wdata),
        .dcache_rdata(dcache_dram_rdata),
        .dcache_rvalid(dcache_dram_rvalid),
        .dcache_ready(dcache_dram_ready)
    );

    // instruction queue
    fifo #(
        .WIDTH($bits(ififo_packet_t)),
        .DEPTH(8),
        .NUM_WAYS(NUM_WAYS)
    ) ififo (
        .*,
        .rst(rst || flush),
        .data_i(ififo_data_i),
        .data_o(ififo_data_o),
        .push(ififo_push),
        .pop_amount(ififo_pop_amount),
        .full_space(ififo_full),
        .empty_space(ififo_space)
    );

    // physical register file
    prf #(
        .SIZE(PRF_SIZE),
        .WPORTS(PRF_WPORTS),
        .COMMIT_WIDTH(COMMIT_WIDTH)
    ) prf (
        .*,
        .rs1_s(prf_rs1_s),
        .rs2_s(prf_rs2_s),
        .rs1_v(prf_rs1_v),
        .rs2_v(prf_rs2_v),
        .prf_wmask(prf_wmask),
        .rd_s(prf_rd_s),
        .rd_v(prf_rd_v),
        .alloc(prf_alloc),
        .new_paddr(prf_new_paddr),
        .dealloc(prf_dealloc),
        .old_paddr(prf_old_paddr),
        .aaddr_validate(prf_aaddr_validate)
    );

    // register aliasing architectural file table (or something idk)
    raaft raaft(
        .*,
        .dp_rd_addr(raaft_dp_rd_addr),
        .new_paddr(raaft_new_paddr),
        .rs1_addr(raaft_rs1_addr),
        .rs2_addr(raaft_rs2_addr),
        .rs1_paddr(raaft_rs1_paddr),
        .rs2_paddr(raaft_rs2_paddr),
        .cm_rd_addr(raaft_cm_rd_addr),
        .new_aaddr(raaft_new_aaddr),
        .old_paddr(raaft_old_paddr)
    );

    // re-order buffer
    rob #(
        .WPORTS(ROB_WPORTS),
        .NUM_WAYS(NUM_WAYS)
    ) rob (
        .*
    );

    lsq #(
      .NUM_WAYS(NUM_WAYS)  
    ) lsq (
        .*
    );
        
    gshare branch_predictor (
        .*
    );

    // Pipeline Stages
    
    s_fetch #(
        .NUM_WAYS(NUM_WAYS)
    ) s_fetch(
        .*
    );


    s_decode #(
        .NUM_WAYS(NUM_WAYS)
    ) s_decode(
        .*
    );

    s_dispatch #(
        .BROADCAST_WIDTH(FUNCTIONAL_UNITS),
        .NUM_WAYS(NUM_WAYS)
    ) s_dispatch(
        .*
    );

    s_issue #(
        .BROADCAST_WIDTH(FUNCTIONAL_UNITS),
        .DEPTH(RESERVATION_DEPTH)
    ) s_issue(
        .*,
        .forwarding_broadcast_valid(prf_wmask)
    );

    // Functional Units
        
    // Index 0 (inst_type=INT): INT/BR
    s_int s_int(
        .*,
        .fu_stage_in(is_fu_instr[0]),
        .fu_stage_out(fu_wb_instr[0]),
        .fu_ready(fu_ready[0])
    );

    // Index 1 (inst_type=MUL): MUL
    s_mul s_mul(
        .*,
        .fu_stage_in(is_fu_instr[1]),
        .fu_stage_out(fu_wb_instr[1]),
        .fu_ready(fu_ready[1])
    );

    // Index 2 (inst_type=DIV): DIV
    s_div s_div(
        .*,
        .fu_stage_in(is_fu_instr[2]),
        .fu_stage_out(fu_wb_instr[2]),
        .fu_ready(fu_ready[2])
    );

    // Index 3 (inst_type=MEM): MEM
    s_mem s_mem(
        .*,
        .fu_stage_in(is_fu_instr[3]),
        .fu_stage_out(fu_wb_instr[3]),
        .fu_ready(fu_ready[3])
    );

    s_writeback #(
        .FUNCTIONAL_UNITS(FUNCTIONAL_UNITS),
        .BROADCAST_WIDTH(PRF_WPORTS),
        .ROB_WPORTS(ROB_WPORTS)
    ) s_writeback(
        .*
    );

    s_commit s_commit(
        .*
    );



    // rvfi order/valid signals
    rvfi_t          rvfi        [4];
    logic           rvfi_valid  [4];
    logic   [63:0]  order_base;
    logic   [63:0]  order       [4];

    logic   [31:0] stallcount;

    always_comb begin
        for (integer unsigned i = 0; i < COMMIT_WIDTH; i++) begin
            rvfi_valid[i]       = !rst && !rob_empty && (i < 32'(rob_commit));
            rvfi[i]             = cm_rob_entry[i].rvfi_data;
            order[i]            = order_base + 64'(i);
        end
        for (integer unsigned i = COMMIT_WIDTH; i < 4; i++) begin
            rvfi_valid[i]       = '0;
            rvfi[i]             = 'x;
            order[i]            = 'x;
        end
    end
    // shaman...
    always_ff @(posedge clk) begin
        for (integer unsigned i = 0; i < COMMIT_WIDTH; i++) begin
            if (rst) begin
                order_base <= 64'd0;
            end else if (!rob_empty) begin
                order_base <= order_base + 64'(rob_commit);
            end
        end
        // if (!rst && rob_commit > '0) begin
        //     for (integer unsigned i = 0; i < COMMIT_WIDTH; i++) begin
        //         if (32'(rob_commit) > i) begin
        //             $display(
        //                 "COMMIT %1d: rvfi_valid=%b commit=%1d order=%d order_base=%d addr=%h head_ptr=%h tail_ptr=%h is_mem=%b is_br=%b",
        //                 i,
        //                 rvfi_valid[i],
        //                 32'(rob_commit),
        //                 32'(order[i]),
        //                 32'(order_base),
        //                 cm_rob_entry[i].rvfi_data.pc_rdata,
        //                 rob.head_ptr,
        //                 rob.tail_ptr,
        //                 (cm_rob_entry[i].rvfi_data.inst[6:0] == op_b_load || cm_rob_entry[i].rvfi_data.inst[6:0] == op_b_store),
        //                 cm_rob_entry[i].rvfi_data.inst[6:0] == op_b_br
        //             );
        //         end
        //     end
        //     $display("");
        // end
        // if (!rst && flush) begin
        //     $display(
        //         "FLUSH!!!"
        //     );
        // end else if (!rst && order_base > 64'd5800) begin
        //     if (dispatch_stall == full) begin
        //         if (prf_space == full) begin
        //             $display(
        //                 "full stalled with reason: PRF"
        //             );
        //         end else if (rob_space == full) begin
        //             $display(
        //                 "full stalled with reason: ROB"
        //             );
        //         end else if ((lsq_space == full) && (s_dispatch.i_type[0] == MEM)) begin
        //             $display(
        //                 "full stalled with reason: LSQ"
        //             );
        //         end else begin
        //             $display(
        //                 "full stalled with reason: Rstation %d full",
        //                 s_dispatch.i_type[0]
        //             );
        //         end
        //     end
        //     if (dispatch_stall == one_left) begin
        //         if (prf_space == one_left) begin
        //             $display(
        //                 "half stalled with reason: PRF"
        //             );
        //         end else if (rob_space == one_left) begin
        //             $display(
        //                 "half stalled with reason: ROB"
        //             );
        //         end else if ((lsq_space == full) && (s_dispatch.i_type[1] == MEM)) begin
        //             $display(
        //                 "half stalled with reason: LSQ"
        //             );
        //         end else if (s_dispatch.i_type[0] == s_dispatch.i_type[1]) begin
        //             $display(
        //                 "half stalled with reason: Rstations match %d %d",
        //                 s_dispatch.i_type[0],
        //                 s_dispatch.i_type[1]
        //             );
        //         end else begin
        //             $display(
        //                 "half stalled with reason: Rstation %d full",
        //                 s_dispatch.i_type[1]
        //             );
        //         end
        //     end
        // end
        
        // // if we stall, call fatal so we don't hang (COMMENT OUT WHEN SYN)
        // if (rst || rob_commit > '0) begin
        //     stallcount <= 'd99;
        // end else begin
        //     stallcount <= stallcount - 'd1;
        // end

        // if (!rst && stallcount == '0) begin
        //     $fatal;
        // end
    end
    
endmodule : cpu