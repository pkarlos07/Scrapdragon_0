module lsq
import rv32im_types::*;
#(
    parameter NUM_WAYS = 2
)
(
    input   logic                       clk,
    input   logic                       rst, flush,

    // ports to assign lsq entry in dispatch
    output  space_t                     lsq_space,
    output  logic   [(LSQ_BITS-1):0]    lsq_idx             [NUM_WAYS],
    input   lsq_entry                   dp_lsq_entry        [NUM_WAYS],
    input   logic                       create_lsq_entry    [NUM_WAYS],

    // commit ports
    input   logic   [COMMIT_BITS:0]     lsq_commit,
    input   logic   [(LSQ_BITS-1):0]    lsq_commit_idx      [COMMIT_WIDTH],
    input   logic   [LSQ_BITS-1:0]      lsq_flush_tail,

    // ports for mem funcitonal unit
    input   logic   [(LSQ_BITS-1):0]    mem_lsq_idx,
    input   lsq_entry                   mem_lsq_entry,
    input   logic                       mem_lsq_edit,

    // writeback ports for forwarding
    output  lsq_entry                   lsq_wb_entry,
    output  logic                       wb_lsq_valid,

    // rob head ptr for loads (wrong path reads)
    input   logic   [(ROB_BITS-1):0]    rob_head_ptr,

    // dcache access ports
    output  logic   [31:0]              dcache_addr,
    output  logic   [3:0]               dcache_rmask,
    output  logic   [3:0]               dcache_wmask,
    input   logic   [31:0]              dcache_rdata,
    output  logic   [31:0]              dcache_wdata,
    input   logic                       dcache_resp
);

    localparam  SB_DEPTH = 4;
    localparam  SB_BITS = $clog2(SB_DEPTH);
    localparam  SB_CNT_W = $clog2(SB_DEPTH + 1);

    lsq_entry                   data            [LSQ_SIZE];     
    logic   [(LSQ_BITS-1):0]    head_ptr;                           // Points to next entry to commit
    logic   [(LSQ_BITS-1):0]    tail_ptr;                           // Points to next avaliable
    logic   [(LSQ_BITS-1):0]    next_head_ptr   [NUM_WAYS + 1];                      
    logic   [(LSQ_BITS-1):0]    next_tail_ptr   [NUM_WAYS + 1];
    logic                       req_active, req_is_load, req_is_miss;

    lsq_entry                   lsq_inst;                           // lsq instruction to execute
    assign lsq_inst = data[head_ptr];

    logic   lsq_empty;
    assign lsq_empty    = (tail_ptr == head_ptr);

    // post commit store buffer signals
    store_t                 sb_data             [SB_DEPTH];
    logic   [SB_BITS-1:0]   sb_head, sb_tail;
    logic   [SB_BITS-1:0]   next_sb_head, next_sb_tail;
    logic   [SB_CNT_W-1:0]  sb_count;
    logic                   store_full;
    logic                   enqueue_store, dequeue_store;
    logic   [SB_BITS-1:0]   sb_idx;

    // load forwarding signals
    logic   [31:0]              fwd_data;
    logic   [3:0]               fwd_mask;
    logic                       load_ready;
    logic                       load_fwd_hit;
    logic                       load_done;
    logic                       can_issue;

    assign store_full       = (sb_count == SB_CNT_W'(unsigned'(SB_DEPTH)));
    assign enqueue_store    = !lsq_empty && lsq_inst.committed && (|lsq_inst.wmask) && !store_full;
    assign dequeue_store    = req_active && !req_is_load && dcache_resp;

    assign load_ready       = !lsq_empty && lsq_inst.ready && (|lsq_inst.rmask) && (lsq_inst.rob_addr == rob_head_ptr);
    assign load_fwd_hit     = load_ready && ((lsq_inst.rmask & fwd_mask) == lsq_inst.rmask);
    assign load_done        = req_active && req_is_load && dcache_resp;
    assign can_issue        = !req_active || (dcache_resp && !req_is_miss);

    assign next_sb_head     = (sb_head == SB_BITS'(SB_DEPTH - 32'd1)) ? '0 : sb_head + 1'b1;
    assign next_sb_tail     = (sb_tail == SB_BITS'(SB_DEPTH - 32'd1)) ? '0 : sb_tail + 1'b1;

    // CHANGE ME FOR N-WAY
    assign lsq_idx[0] = tail_ptr;
    assign lsq_idx[1] = create_lsq_entry[0] ? next_tail_ptr[1] : tail_ptr;

    // store-to-load forwarding lookup
    always_comb begin
        fwd_data    = '0;
        fwd_mask    = '0;
        sb_idx      = sb_head;
        for (integer unsigned i = 0; i < SB_DEPTH; i++) begin
            if (SB_CNT_W'(i) < sb_count) begin
                if (sb_data[sb_idx].addr[31:2] == lsq_inst.addr[31:2]) begin
                    for (integer unsigned b = 0; b < 4; b++) begin
                        if (sb_data[sb_idx].wmask[b]) begin
                            fwd_data[b*8 +: 8] = sb_data[sb_idx].wdata[b*8 +: 8];
                            fwd_mask[b]        = 1'b1;
                        end
                    end
                end
            end
            sb_idx = (sb_idx == SB_BITS'(SB_DEPTH - 32'd1)) ? '0 : sb_idx + 1'b1;
        end
    end

    always_comb begin
        next_head_ptr[0] = head_ptr;
        next_tail_ptr[0] = tail_ptr;
        for (integer unsigned w = 1; w < unsigned'(NUM_WAYS+1); w++) begin
            next_head_ptr[w]    = (next_head_ptr[w - 1] == LSQ_BITS'(LSQ_SIZE - 1'd1))
                        ? '0 : head_ptr + LSQ_BITS'(w);
            next_tail_ptr[w]    = (next_tail_ptr[w - 1] == LSQ_BITS'(LSQ_SIZE - 1'd1))
                        ? '0 : tail_ptr + LSQ_BITS'(w);
        end

        unique case (head_ptr)
            next_tail_ptr[1]:   lsq_space = full;
            next_tail_ptr[2]:   lsq_space = one_left;
            default:            lsq_space = two_or_more;
        endcase
    end

    always_comb begin
        dcache_addr         = '0;
        dcache_wdata        = '0;
        dcache_rmask        = '0;
        dcache_wmask        = '0;

        // execute request if ready
        if (can_issue) begin
            if (load_ready && !(req_active && req_is_load) && !(lsq_inst.rmask & fwd_mask)) begin
                // load request to dcache for independent loads
                dcache_addr     = lsq_inst.addr;
                dcache_rmask    = lsq_inst.rmask;
            end else if (sb_count > SB_CNT_W'(dequeue_store)) begin
                // execute from store buffer
                dcache_addr     = sb_data[dequeue_store ? next_sb_head : sb_head].addr;
                dcache_wdata    = sb_data[dequeue_store ? next_sb_head : sb_head].wdata;
                dcache_wmask    = sb_data[dequeue_store ? next_sb_head : sb_head].wmask;
            end else if (enqueue_store) begin
                // issue the first committed store while it enters the empty buffer
                dcache_addr     = lsq_inst.addr;
                dcache_wdata    = lsq_inst.wdata;
                dcache_wmask    = lsq_inst.wmask;
            end
        end
    end



    // ff for editing lsq table size 
    always_ff @(posedge clk) begin
        // debug
        // $display(
        //         "LSQ:      head_ptr=%h tail_ptr=%h create_lsq_entry=%b mem_lsq_edit=%b",
        //         head_ptr,
        //         tail_ptr,
        //         {create_lsq_entry[0], create_lsq_entry[1]},
        //         mem_lsq_edit
        //     );
        // $display(
        //         "LSQ:      entry[%2d]: addr=%h rmask=%h wmask=%h committed=%b ready=%b rob_addr=%h",
        //         4,
        //         data[4].addr,
        //         data[4].rmask,
        //         data[4].wmask,
        //         data[4].committed,
        //         data[4].ready,
        //         data[4].rob_addr
        //     );
        // for (integer unsigned i = 0; i < LSQ_SIZE; i++) begin
        //     $display(
        //         "LSQ:      entry[%2d]: addr=%h rmask=%h wmask=%h committed=%b ready=%b rob_addr=%h",
        //         i,
        //         data[i].addr,
        //         data[i].rmask,
        //         data[i].wmask,
        //         data[i].committed,
        //         data[i].ready,
        //         data[i].rob_addr
        //     );
        // end
        // $display("");
        
        if (rst) begin
            // lsq
            for (integer unsigned i = 0; i < LSQ_SIZE; i++) begin
                data[i]     <= '0;
            end
            head_ptr        <= '0;
            tail_ptr        <= '0;
        end else begin
            // create lsq entry
            // hardcoded to 2 ways currently, unless next_tail_ptr expanded
            for (integer unsigned w = 0; w < NUM_WAYS; w++) begin
                if (create_lsq_entry[w]) begin
                    data[lsq_idx[w]]  <= dp_lsq_entry[w];
                    tail_ptr          <= lsq_idx[w] + 1'b1;
                end
            end

            // commit lsq_commit instructions
            for (integer unsigned i=0; i<COMMIT_WIDTH; i++) begin
                if ((i < 32'(lsq_commit))) begin
                    data[lsq_commit_idx[i]].committed   <= 1'b1;
                end
            end

            // update lsq entry from mem
            if (mem_lsq_edit) begin
                data[mem_lsq_idx]   <= mem_lsq_entry;
            end

            // advance lsq head on store enqueue, dcache load completion, or forwarded load
            if (enqueue_store || load_done || load_fwd_hit) begin
                head_ptr            <= next_head_ptr[1];
            end

            if (flush) begin
                tail_ptr            <= lsq_flush_tail;
            end
        end
    end

    // store buffer handling
    always_ff @(posedge clk) begin
        if (rst) begin
            for (integer unsigned i = 0; i < SB_DEPTH; i++) begin
                sb_data[i] <= '0;
            end
            sb_head         <= '0;
            sb_tail         <= '0;
            sb_count        <= '0;
        end else begin
            // store buffer push / pop
            if (enqueue_store) begin
                sb_data[sb_tail].addr   <= lsq_inst.addr;
                sb_data[sb_tail].wdata  <= lsq_inst.wdata;
                sb_data[sb_tail].wmask  <= lsq_inst.wmask;
                sb_tail <= next_sb_tail;
            end

            if (dequeue_store) begin
                sb_head <= next_sb_head;
            end

            unique case ({enqueue_store, dequeue_store})
                2'b10:   sb_count <= sb_count + 1'b1;
                2'b01:   sb_count <= sb_count - 1'b1;
                default: sb_count <= sb_count;
            endcase
        end
    end

    // load writeback pipeline register update
    always_ff @(posedge clk) begin
        if (rst || flush) begin
            wb_lsq_valid    <= 1'b0;
        end else begin
            wb_lsq_valid    <= load_fwd_hit || load_done;
        end

        if (rst)
            lsq_wb_entry    <= '0;
        else begin
            lsq_wb_entry        <= lsq_inst;
            lsq_wb_entry.rdata  <= load_fwd_hit ? fwd_data : dcache_rdata;
        end
        
        if (rst) begin
            req_active      <= 1'b0;
            req_is_load     <= 1'b0;
            req_is_miss     <= 1'b0;
        end else if (can_issue && (|dcache_rmask || |dcache_wmask)) begin
            req_active      <= 1'b1;
            req_is_load     <= |dcache_rmask;
            req_is_miss     <= 1'b0;
        end else if (dcache_resp) begin
            req_active      <= 1'b0;
            req_is_miss     <= 1'b0;
        end else if (req_active) begin
            req_is_miss     <= 1'b1;
        end
    end

endmodule : lsq