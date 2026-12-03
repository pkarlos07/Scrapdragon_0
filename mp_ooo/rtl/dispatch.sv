module s_dispatch
import rv32im_types::*;
#(
    parameter BROADCAST_WIDTH = 4,
    parameter FUNCTIONAL_UNITS = BROADCAST_WIDTH,
    parameter NUM_WAYS = 2
)
(
    //input   logic                       clk,
    input   logic                       rst,
    input   logic                       flush,

    input   stage_reg_t                 id_dp_instr [NUM_WAYS], //TODO
    output  stage_reg_t                 dp_is_instr [FUNCTIONAL_UNITS],
    output  logic                       dp_is_valid [FUNCTIONAL_UNITS],
    input   logic                       is_dp_full  [FUNCTIONAL_UNITS],

    // raaft ports
    input   logic   [(PRF_BITS-1):0]    raaft_rs1_paddr [NUM_WAYS], //TODO
    input   logic   [(PRF_BITS-1):0]    raaft_rs2_paddr [NUM_WAYS], //TODO
    //input   logic                       raaft_rs1_valid, raaft_rs2_valid,

    output  logic   [4:0]               raaft_dp_rd_addr    [NUM_WAYS], //TODO
    output  logic   [(PRF_BITS-1):0]    raaft_new_paddr     [NUM_WAYS], //TODO
    output  logic   [4:0]               raaft_rs1_addr      [NUM_WAYS], //TODO
    output  logic   [4:0]               raaft_rs2_addr      [NUM_WAYS], //TODO
    output  logic                       raaft_dp_we         [NUM_WAYS], //TODO

    // prf ports
    input   logic   [(PRF_BITS-1):0]    prf_new_paddr       [NUM_WAYS], //TODO
    input   logic   [31:0]              prf_rs1_v           [NUM_WAYS], //TODO
    input   logic   [31:0]              prf_rs2_v           [NUM_WAYS], //TODO
    input   logic                       prf_rs1_valid       [NUM_WAYS], //TODO
    input   logic                       prf_rs2_valid       [NUM_WAYS], //TODO
    input   space_t                     prf_full,                       //TODO

    output  logic                       prf_alloc           [NUM_WAYS], //TODO
    output  logic   [(PRF_BITS-1):0]    prf_rs1_s           [NUM_WAYS], //TODO
    output  logic   [(PRF_BITS-1):0]    prf_rs2_s           [NUM_WAYS], //TODO

    // rob ports
    input   space_t                     rob_full,                       //TODO
    output  rob_entry                   dp_rob_entry        [NUM_WAYS], //TODO
    output  logic                       rob_create_entry    [NUM_WAYS], //TODO
    input   logic   [(ROB_BITS-1):0]    rob_idx             [NUM_WAYS], //TODO

    // lsq ports
    input   space_t                     lsq_full,                       //TODO
    output  logic                       create_lsq_entry    [NUM_WAYS], //TODO
    output  lsq_entry                   dp_lsq_entry        [NUM_WAYS], //TODO
    input   logic   [(LSQ_BITS-1):0]    lsq_idx             [NUM_WAYS], //TODO

    output  space_t                     dispatch_stall   // send to fetch&decode
);

    inst_type   i_type;
    assign i_type = id_dp_instr.i_type;

    logic       dispatch_valid [NUM_WAYS];
    assign dispatch_valid = !rst && !flush && id_dp_instr.valid && !dispatch_stall;
    always_comb begin
        
    end
    assign dispatch_stall = !rst && (prf_full   || rob_full
                                                || (lsq_full && i_type == MEM && id_dp_instr.valid)
                                                || (is_dp_full[i_type] && id_dp_instr.valid));

    always_comb begin
        raaft_rs1_addr          = id_dp_instr.rs1_addr;
        raaft_rs2_addr          = id_dp_instr.rs2_addr;
        prf_rs1_s               = raaft_rs1_paddr;
        prf_rs2_s               = raaft_rs2_paddr;
        if (!dispatch_valid) begin
            prf_alloc           = '0;
            raaft_new_paddr     = 'x;
            raaft_dp_rd_addr    = 'x;
            raaft_dp_we         = '0;
        end else begin
            // prf inputs
            // get new prf entry (for rd)
            prf_alloc           = id_dp_instr.regf_we && (id_dp_instr.rd_addr != 5'd0);
            // store new prf entry in raaft (for rd)
            raaft_dp_we         = id_dp_instr.regf_we && (id_dp_instr.rd_addr != 5'd0);
            raaft_new_paddr     = prf_new_paddr;
            raaft_dp_rd_addr    = id_dp_instr.rd_addr;
        end
    end

    // make rob entry
    always_comb begin
        dp_rob_entry                = '0;
        rob_create_entry            = '0;
        if (dispatch_valid) begin
        // rob entry = valid, done, i_type, rd_addr, rd_paddr, br_pred, br_taken
            dp_rob_entry.valid      = id_dp_instr.valid;
            dp_rob_entry.done       = '0;
            dp_rob_entry.i_type     = i_type;
            dp_rob_entry.rd_aaddr   = id_dp_instr.regf_we ? id_dp_instr.rd_addr : 5'd0; 
            dp_rob_entry.rd_paddr   = (id_dp_instr.regf_we && id_dp_instr.rd_addr != 5'd0) ? prf_new_paddr : '0;
            dp_rob_entry.br_prediction  = id_dp_instr.br_prediction;
            dp_rob_entry.is_branch  = id_dp_instr.is_jump || id_dp_instr.is_branch;
            dp_rob_entry.lsq_idx    = lsq_idx;
            dp_rob_entry.is_store   = (id_dp_instr.opcode == op_b_store);
            rob_create_entry        = '1;
        end
    end

    // make lsq entry (dont populate any data yet, just get index)
    always_comb begin
        dp_lsq_entry                = '0;
        create_lsq_entry = dispatch_valid && (i_type == MEM);
    end

    always_comb begin
        for (integer i = 0; i < FUNCTIONAL_UNITS; i++) begin
            dp_is_instr[i]              = '0;
            dp_is_valid[i]              = '0;
        end
        if (dispatch_valid) begin
            dp_is_instr[i_type]             = id_dp_instr;
            dp_is_valid[i_type]             = id_dp_instr.valid;

            dp_is_instr[i_type].rs1_v       = prf_rs1_v;
            dp_is_instr[i_type].rs1_paddr   = raaft_rs1_paddr;
            dp_is_instr[i_type].rs2_v       = prf_rs2_v;
            dp_is_instr[i_type].rs2_paddr   = raaft_rs2_paddr;
            dp_is_instr[i_type].rs1_valid   = prf_rs1_valid;
            dp_is_instr[i_type].rs2_valid   = prf_rs2_valid;
            dp_is_instr[i_type].rs1_rdy     = '1;
            dp_is_instr[i_type].rs2_rdy     = '1;
            dp_is_instr[i_type].rd_paddr    = (id_dp_instr.regf_we && id_dp_instr.rd_addr != 5'd0) ? prf_new_paddr : '0;
            dp_is_instr[i_type].rob_addr    = rob_idx; 
        end
    end

    // always_ff @(posedge clk) begin
    //     $display(
    //             "DISPATCH: dispatch_stall=%b rs_full=%b i_type=%1d prf_full=%b rob_full=%b lsq_full=%b addr=%h flush=%b",
    //             dispatch_stall,
    //             is_dp_full[i_type],
    //             i_type,
    //             prf_full,
    //             rob_full,
    //             lsq_full,
    //             id_dp_instr.pc,
    //             flush
    //         );
    // end
endmodule : s_dispatch