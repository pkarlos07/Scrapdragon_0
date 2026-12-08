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
    input   logic   [(RSIZE-1):0]   icache_rdata,
    input   logic                   icache_resp,
    input   logic                   icache_crosses_boundary,

    output  ififo_packet_t          ififo_data_i    [NUM_WAYS],
    output  logic   [1:0]           ififo_push,
    input   space_t                 ififo_full,
    input   logic                   br_fetch,
    input   logic                   br_prediction   [NUM_WAYS],
    input   logic   [31:0]          br_fetch_addr,
    output  logic   [31:0]          pc_cur          [NUM_WAYS],
    input   pht_entry_t             pred_pht        [NUM_WAYS]
); 

    localparam logic [31:0] RESET_PC    = 32'haaaaa000;
    
    logic   [31:0]  pc;
    logic   [31:0]  pc_next;

    logic           fetch;
    logic           stale_fetch;

    logic           way_is_jal      [NUM_WAYS];
    logic           predicted_taken [NUM_WAYS];
    logic   [31:0]  fetch_off       [NUM_WAYS];
    logic           way_take_br     [NUM_WAYS];
    logic   [31:0]  way_br_target   [NUM_WAYS];
    instr_t         inst            [NUM_WAYS];

    // assignment logic for multi-way branch prediction
    // also determines target branch
    always_comb begin
        inst[0]     = icache_rdata[31:0];
        inst[1]     = icache_rdata[63:32];

        for (integer unsigned w = 0; w < NUM_WAYS; w++) begin
            pc_cur[w]           = icache_addr + (w * 32'd4);
            way_is_jal[w]       = (inst[w].j_type.opcode == op_b_jal);
            predicted_taken[w]  = way_is_jal[w] || ((inst[w].b_type.opcode == op_b_br) && br_prediction[w]);

            if (way_is_jal[w]) begin
                fetch_off[w] = {
                    {12{inst[w].j_type.imm[31]}},
                    inst[w].j_type.imm[19:12],
                    inst[w].j_type.imm[20],
                    inst[w].j_type.imm[30:21],
                    1'b0
                };
            end else begin
                fetch_off[w] = {
                    {20{inst[w].b_type.imm_b_top[31]}},
                    inst[w].b_type.imm_b_bot[7],
                    inst[w].b_type.imm_b_top[30:25],
                    inst[w].b_type.imm_b_bot[11:8],
                    1'b0
                };
            end

            way_br_target[w] = (pc + w * 32'd4) + fetch_off[w];
        end

        way_take_br[0]      = fetch && !flush && predicted_taken[0];
        way_take_br[1]      = (ififo_push == 2'd2) && predicted_taken[1];
    end

    always_comb begin
        fetch        = (icache_resp) && !(ififo_full == full) && !stale_fetch;
        
        if (rst || !icache_resp || (ififo_full == full) || flush || stale_fetch) begin
            ififo_push = 2'd0; // don't push!
        end else if (way_take_br[0] || icache_crosses_boundary || (ififo_full == one_left)) begin
            ififo_push = 2'd1; // push only one!
        end else begin
            ififo_push = 2'd2; // push both!
        end
    end

    // assign instruction packet information
    always_comb begin
        for (integer unsigned w = 0; w < NUM_WAYS; w++) begin
            ififo_data_i[w].br_prediction   = predicted_taken[w];
            ififo_data_i[w].pht_old         = pred_pht[w];
            ififo_data_i[w].inst            = inst[w];
            ififo_data_i[w].pc              = pc + (w * 32'd4);
        end
    end

    // static
    always_comb begin
        pc_next     = pc;
        if (br_fetch)
            pc_next = br_fetch_addr;
        else if (way_take_br[0])
            pc_next = way_br_target[0];
        else if (way_take_br[1])
            pc_next = way_br_target[1];
        else if (ififo_push == 2'd2)
            pc_next = pc + 32'd8;
        else if (ififo_push == 2'd1)
            pc_next = pc + 32'd4;
    end

    // fetch instruction
    always_comb begin
        if (rst) begin
            icache_addr     = RESET_PC;
            icache_rmask    = 4'b0000;
        end else begin
            icache_rmask    = 4'b1111;
            if (fetch || br_fetch)
                icache_addr = pc_next;
            else
                icache_addr = pc;
        end
    end


    // iterate pc
    always_ff @(posedge clk) begin
        // $display(
        //         "FETCH   : flush=%b fetch=%b br_fetch=%b addr=%h br_fetch_addr=%h icache_rdata=%h icache_addr=%h icache_resp=%b ififo_full=%b boundary=%b",
        //         flush,
        //         fetch,
        //         br_fetch,
        //         pc,
        //         br_fetch_addr,
        //         icache_rdata,
        //         icache_addr,
        //         icache_resp,
        //         ififo_full,
        //         icache_crosses_boundary
        //     );
        if (rst)
            pc      <= RESET_PC;
        else if (fetch || br_fetch)
            pc      <= pc_next;
    end

    // a flush during a pending fetch still needs 
    //      to wait for the stale fetch before reading the next pc
    always_ff @(posedge clk) begin
        if (rst) begin
            stale_fetch <= '0;
        end else if (flush) begin
            stale_fetch <= 1'b1;
        end else if (icache_resp) begin
            stale_fetch <= '0;
        end
    end

endmodule : s_fetch