module s_dispatch
import rv32im_types::*;
#(
    parameter BROADCAST_WIDTH = 4,
    parameter FUNCTIONAL_UNITS = BROADCAST_WIDTH,
    parameter NUM_WAYS = 2
)
(
    // input   logic                       clk,
    input   logic                       rst,
    input   logic                       flush,

    input   stage_reg_t                 id_dp_instr         [NUM_WAYS], 
    output  stage_reg_t                 dp_is_instr         [FUNCTIONAL_UNITS],
    output  logic                       dp_is_valid         [FUNCTIONAL_UNITS],
    input   logic                       is_dp_full          [FUNCTIONAL_UNITS],

    // raaft ports
    input   logic   [(PRF_BITS-1):0]    raaft_rs1_paddr     [NUM_WAYS], 
    input   logic   [(PRF_BITS-1):0]    raaft_rs2_paddr     [NUM_WAYS], 

    output  logic   [4:0]               raaft_dp_rd_addr    [NUM_WAYS],
    output  logic   [(PRF_BITS-1):0]    raaft_new_paddr     [NUM_WAYS], 
    output  logic   [4:0]               raaft_rs1_addr      [NUM_WAYS], 
    output  logic   [4:0]               raaft_rs2_addr      [NUM_WAYS], 
    output  logic                       raaft_dp_we         [NUM_WAYS], 

    // prf ports
    input   logic   [(PRF_BITS-1):0]    prf_new_paddr       [NUM_WAYS], 
    input   logic   [31:0]              prf_rs1_v           [NUM_WAYS], 
    input   logic   [31:0]              prf_rs2_v           [NUM_WAYS], 
    input   logic                       prf_rs1_valid       [NUM_WAYS], 
    input   logic                       prf_rs2_valid       [NUM_WAYS], 
    input   space_t                     prf_space,                      

    output  logic                       prf_alloc           [NUM_WAYS], 
    output  logic   [(PRF_BITS-1):0]    prf_rs1_s           [NUM_WAYS], 
    output  logic   [(PRF_BITS-1):0]    prf_rs2_s           [NUM_WAYS], 

    // rob ports
    input   space_t                     rob_space,                      
    output  rob_entry                   dp_rob_entry        [NUM_WAYS], 
    output  logic                       rob_create_entry    [NUM_WAYS], 
    input   logic   [(ROB_BITS-1):0]    rob_idx             [NUM_WAYS], 

    // lsq ports
    input   space_t                     lsq_space,                      
    output  logic                       create_lsq_entry    [NUM_WAYS], 
    output  lsq_entry                   dp_lsq_entry        [NUM_WAYS], 
    input   logic   [(LSQ_BITS-1):0]    lsq_idx             [NUM_WAYS], 

    output  space_t                     dispatch_stall   // send to fetch&decode
);

    inst_type   i_type [NUM_WAYS];
    assign i_type[0] = id_dp_instr[0].i_type;
    assign i_type[1] = id_dp_instr[1].i_type;

    logic       needs_reg       [NUM_WAYS];

    logic       dispatch_valid [NUM_WAYS];
    assign dispatch_valid[0] = !rst && !flush && id_dp_instr[0].valid && !(dispatch_stall == full);
    assign dispatch_valid[1] = dispatch_valid[0] && id_dp_instr[1].valid && (dispatch_stall == two_or_more);

    // always_ff @(posedge clk) begin
    //     $display(
    //             "DISPATCH: dispatch_stall=%2b dispatch_valid=%2b i_type[0]=%2b i_type[1]=%2b prf_space=%2b rob_space=%2b lsq_space=%2b addr[0]=%h addr[1]=%h flush=%b",
    //             dispatch_stall,
    //             {dispatch_valid[0], dispatch_valid[1]},
    //             i_type[0],
    //             i_type[1],
    //             prf_space,
    //             rob_space,
    //             lsq_space,
    //             id_dp_instr[0].pc,
    //             id_dp_instr[1].pc,
    //             flush
    //         );
    // end
 
    always_comb begin
        for (integer unsigned w = 0; w < NUM_WAYS; w++) begin
            needs_reg[w]    = id_dp_instr[w].regf_we && id_dp_instr[w].rd_addr != '0;
        end
        dispatch_stall = two_or_more;
        if (!rst) begin
            if ((prf_space == full)
                        || (rob_space == full)
                        || ((lsq_space == full) && (i_type[0] == MEM))
                        || (is_dp_full[i_type[0]])
                        && (id_dp_instr[0].valid)) begin // if way 0 is invalid, don't stall all
                dispatch_stall = full;
            end else if ((prf_space == one_left)   
                        || (rob_space == one_left)
                        || ((lsq_space == full) && (i_type[1] == MEM)) 
                        || (is_dp_full[i_type[1]])
                        || (i_type[0] == i_type[1]) // additionally, if both ways go to the same fu, then we can only send 1 per cycle
                        && (id_dp_instr[1].valid)) begin // if way 1 is invalid, don't stall half
                dispatch_stall = one_left;
            end
        end
    end

    always_comb begin
        for (integer unsigned i = 0; i < NUM_WAYS; i++) begin
            raaft_rs1_addr[i]          = id_dp_instr[i].rs1_addr;
            raaft_rs2_addr[i]          = id_dp_instr[i].rs2_addr;
            prf_rs1_s[i]               = raaft_rs1_paddr[i];
            prf_rs2_s[i]               = raaft_rs2_paddr[i];
            if (!dispatch_valid[i]) begin
                prf_alloc[i]           = '0;
                raaft_new_paddr[i]     = 'x;
                raaft_dp_rd_addr[i]    = 'x;
                raaft_dp_we[i]         = '0;
            end else begin
                // prf inputs
                // get new prf entry (for rd)
                prf_alloc[i]           = id_dp_instr[i].regf_we && (id_dp_instr[i].rd_addr != 5'd0);
                // store new prf entry in raaft (for rd)
                raaft_dp_we[i]         = id_dp_instr[i].regf_we && (id_dp_instr[i].rd_addr != 5'd0);
                raaft_new_paddr[i]     = prf_new_paddr[i];
                raaft_dp_rd_addr[i]    = id_dp_instr[i].rd_addr;
            end
        end
    end

    // make rob entry
    always_comb begin
        for (integer unsigned i=0; i<NUM_WAYS; i++) begin
            dp_rob_entry[i]                = '0;
            rob_create_entry[i]            = '0;
            if (dispatch_valid[i]) begin
            // rob entry = valid, done, i_type, rd_addr, rd_paddr, br_pred, br_taken
                dp_rob_entry[i].valid      = id_dp_instr[i].valid;
                dp_rob_entry[i].done       = '0;
                dp_rob_entry[i].i_type     = i_type[i];
                dp_rob_entry[i].rd_aaddr   = id_dp_instr[i].regf_we ? id_dp_instr[i].rd_addr : 5'd0; 
                dp_rob_entry[i].rd_paddr   = (id_dp_instr[i].regf_we && id_dp_instr[i].rd_addr != 5'd0) ? prf_new_paddr[i] : '0;
                dp_rob_entry[i].br_prediction  = id_dp_instr[i].br_prediction;
                dp_rob_entry[i].pht_old    = id_dp_instr[i].pht_old;
                dp_rob_entry[i].pc         = id_dp_instr[i].pc;
                dp_rob_entry[i].is_branch  = id_dp_instr[i].is_jump || id_dp_instr[i].is_branch;
                dp_rob_entry[i].is_cond_branch = id_dp_instr[i].is_branch;
                dp_rob_entry[i].lsq_idx    = lsq_idx[i];
                dp_rob_entry[i].is_store   = (id_dp_instr[i].opcode == op_b_store);
                rob_create_entry[i]        = '1;
            end
        end
    end

    // make lsq entry (dont populate any data yet, just get index)
    always_comb begin
        dp_lsq_entry[0]                = '0;
        create_lsq_entry[0] = dispatch_valid[0] && (i_type[0] == MEM);
        dp_lsq_entry[1]                = '0;
        create_lsq_entry[1] = dispatch_valid[1] && (i_type[1] == MEM);
    end

    always_comb begin
        for (integer i = 0; i < FUNCTIONAL_UNITS; i++) begin
            dp_is_instr[i]              = '0;
            dp_is_valid[i]              = '0;
        end
        if (dispatch_valid[0]) begin
            dp_is_instr[i_type[0]]             = id_dp_instr[0];
            dp_is_valid[i_type[0]]             = id_dp_instr[0].valid;

            dp_is_instr[i_type[0]].rs1_v       = prf_rs1_v[0];
            dp_is_instr[i_type[0]].rs1_paddr   = raaft_rs1_paddr[0];
            dp_is_instr[i_type[0]].rs2_v       = prf_rs2_v[0];
            dp_is_instr[i_type[0]].rs2_paddr   = raaft_rs2_paddr[0];
            dp_is_instr[i_type[0]].rs1_valid   = prf_rs1_valid[0];
            dp_is_instr[i_type[0]].rs2_valid   = prf_rs2_valid[0];
            dp_is_instr[i_type[0]].rs1_rdy     = '1;
            dp_is_instr[i_type[0]].rs2_rdy     = '1;
            dp_is_instr[i_type[0]].rd_paddr    = (id_dp_instr[0].regf_we && id_dp_instr[0].rd_addr != 5'd0) ? prf_new_paddr[0] : '0;
            dp_is_instr[i_type[0]].rob_addr    = rob_idx[0]; 
        end
        if (dispatch_valid[1]) begin // we have aready checked that i_type[0] != i_type[1]
            dp_is_instr[i_type[1]]             = id_dp_instr[1];
            dp_is_valid[i_type[1]]             = id_dp_instr[1].valid;

            dp_is_instr[i_type[1]].rs1_v       = prf_rs1_v[1];
            dp_is_instr[i_type[1]].rs1_paddr   = raaft_rs1_paddr[1];
            dp_is_instr[i_type[1]].rs2_v       = prf_rs2_v[1];
            dp_is_instr[i_type[1]].rs2_paddr   = raaft_rs2_paddr[1];
            dp_is_instr[i_type[1]].rs1_valid   = prf_rs1_valid[1];
            dp_is_instr[i_type[1]].rs2_valid   = prf_rs2_valid[1];
            dp_is_instr[i_type[1]].rs1_rdy     = '1;
            dp_is_instr[i_type[1]].rs2_rdy     = '1;
            dp_is_instr[i_type[1]].rd_paddr    = (id_dp_instr[1].regf_we && id_dp_instr[1].rd_addr != 5'd0) ? prf_new_paddr[1] : '0;
            dp_is_instr[i_type[1]].rob_addr    = rob_idx[1];

            if (needs_reg[0] && id_dp_instr[0].rd_addr == id_dp_instr[1].rs1_addr) begin
                dp_is_instr[i_type[1]].rs1_paddr = prf_new_paddr[0];
                dp_is_instr[i_type[1]].rs1_valid = 1'b0;
            end

            if (needs_reg[0] && id_dp_instr[0].rd_addr == id_dp_instr[1].rs2_addr) begin
                dp_is_instr[i_type[1]].rs2_paddr = prf_new_paddr[0];
                dp_is_instr[i_type[1]].rs2_valid = 1'b0;
            end 
        end
    end
endmodule : s_dispatch