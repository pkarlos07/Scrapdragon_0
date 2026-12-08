module lsq
import rv32im_types::*;
#(
    parameter NUM_WAYS = 2,
    parameter STORE_DEPTH = 4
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

    lsq_entry                   data            [LSQ_SIZE];     
    logic   [(LSQ_BITS-1):0]    head_ptr;                           // Points to next entry to commit
    logic   [(LSQ_BITS-1):0]    tail_ptr;                           // Points to next avaliable
    logic   [(LSQ_BITS-1):0]    next_head_ptr   [NUM_WAYS + 1];                      
    logic   [(LSQ_BITS-1):0]    next_tail_ptr   [NUM_WAYS + 1];

    logic   [(LSQ_BITS-1):0]    last_commit_idx;

    lsq_entry                   lsq_inst;                           // lsq instruction to execute
    assign lsq_inst = data[head_ptr];

    logic   lsq_empty;
    assign lsq_empty    = (tail_ptr == head_ptr);

    // post commit store buffer fifo signals
    store_t store_in                            [NUM_WAYS];
    store_t store_out                           [NUM_WAYS];
    space_t store_space, store_occupancy;
    logic   store_empty, enqueue_store, load_done;

    assign store_in[0] = {lsq_inst.addr, lsq_inst.wdata, lsq_inst.wmask};
    assign store_in[1] = '0;
    assign store_empty = store_occupancy == empty;
    assign enqueue_store = !lsq_empty && lsq_inst.committed && (|lsq_inst.wmask) && (store_space != full);
    assign load_done = store_empty && !lsq_empty && dcache_resp && (|lsq_inst.rmask);

    // CHANGE ME FOR N-WAY
    assign lsq_idx[0] = tail_ptr;
    assign lsq_idx[1] = create_lsq_entry[0] ? next_tail_ptr[1] : tail_ptr;

    fifo #(
        .WIDTH($bits(store_t)),
        .DEPTH(STORE_DEPTH + 1),
        .NUM_WAYS(2)
    ) store_buffer (
        .clk, .rst,
        .data_i(store_in),
        .data_o(store_out),
        .push({1'b0, enqueue_store}),
        .pop_amount({1'b0, !store_empty && dcache_resp}),
        .full_space(store_space),
        .empty_space(store_occupancy)
    );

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
        lsq_wb_entry        = '0;
        wb_lsq_valid        = '0;

        // execute request if ready
        if (!dcache_resp) begin
            if (!store_empty) begin
                // execute from store buffer
                dcache_addr     = store_out[0].addr;
                dcache_wdata    = store_out[0].wdata;
                dcache_wmask    = store_out[0].wmask;
            end else if (enqueue_store) begin
                // issue the first committed store while it enters the empty fifo
                dcache_addr     = lsq_inst.addr;
                dcache_wdata    = lsq_inst.wdata;
                dcache_wmask    = lsq_inst.wmask;
            end else if (!lsq_empty && lsq_inst.ready && |(lsq_inst.rmask) && lsq_inst.rob_addr == rob_head_ptr) begin
                // load request, execute following s_mem (ready)
                dcache_addr     = lsq_inst.addr;
                dcache_rmask    = lsq_inst.rmask;
            end
        end

        // begin writeback for reads
        if (load_done) begin
            lsq_wb_entry        = data[head_ptr];
            lsq_wb_entry.rdata  = dcache_rdata;
            wb_lsq_valid        = '1;
        end else begin
            wb_lsq_valid        = '0;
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
            for (integer unsigned i = 0; i < LSQ_SIZE; i++) begin
                data[i]     <= '0;
            end
            head_ptr        <= '0;
            tail_ptr        <= '0;
            last_commit_idx <= '0;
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
                    data[lsq_commit_idx[i]].committed   <= '1;
                    last_commit_idx                     <= lsq_commit_idx[i];
                end
            end

            // update lsq entry from mem
            if (mem_lsq_edit) begin
                data[mem_lsq_idx]   <= mem_lsq_entry;
            end

            if (enqueue_store || load_done) begin
                head_ptr            <= next_head_ptr[1];
            end

            if (flush) begin
                tail_ptr            <= lsq_flush_tail;
            end
        end
    end

endmodule : lsq