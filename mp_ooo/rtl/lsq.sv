module lsq
import rv32im_types::*;
(
    input   logic                   clk,
    input   logic                   rst, flush,

    // ports to assign lsq entry in dispatch
    output  logic                               lsq_full,
    output  logic   [(LSQ_BITS-1):0]            lsq_idx,
    input   lsq_entry                           dp_lsq_entry,
    input   logic                               create_lsq_entry,

    // commit ports
    input   logic   [COMMIT_BITS:0]             lsq_commit,
    input   logic   [(LSQ_BITS-1):0]            lsq_commit_idx  [COMMIT_WIDTH],
    input   logic   [LSQ_BITS-1:0]              lsq_flush_tail,

    // ports for mem funcitonal unit
    input   logic   [(LSQ_BITS-1):0]            mem_lsq_idx,
    input   lsq_entry                           mem_lsq_entry,
    input   logic                               mem_lsq_edit,

    // writeback ports for forwarding
    output  lsq_entry                           lsq_wb_entry,
    output  logic                               wb_lsq_valid,

    // rob head ptr for loads (wrong path reads)
    input   logic   [(ROB_BITS-1):0]            rob_head_ptr,

    // dcache access ports
    output  logic   [31:0]          dcache_addr,
    output  logic   [3:0]           dcache_rmask,
    output  logic   [3:0]           dcache_wmask,
    input   logic   [31:0]          dcache_rdata,
    output  logic   [31:0]          dcache_wdata,
    input   logic                   dcache_resp
);

    lsq_entry                   data            [LSQ_SIZE];     
    logic   [(LSQ_BITS-1):0]    head_ptr;                           // Points to next entry to commit
    logic   [(LSQ_BITS-1):0]    tail_ptr;                           // Points to next avaliable
    logic   [(LSQ_BITS-1):0]    next_head_ptr;                      
    logic   [(LSQ_BITS-1):0]    next_tail_ptr;

    logic   [(LSQ_BITS-1):0]    last_commit_idx;

    lsq_entry                   lsq_inst;                           // lsq instruction to execute
    assign lsq_inst = data[head_ptr];

    logic   lsq_empty;
    assign lsq_empty    = (tail_ptr == head_ptr);
    assign lsq_full     = (next_tail_ptr == head_ptr);

    assign lsq_idx      = tail_ptr;

    always_comb begin
        next_head_ptr   = (head_ptr == LSQ_BITS'(LSQ_SIZE - 1'd1))
                     ? '0 : head_ptr + 1'd1;
        next_tail_ptr   = (tail_ptr == LSQ_BITS'(LSQ_SIZE - 1'd1))
                     ? '0 : tail_ptr + 1'd1;
    end

    always_comb begin
        dcache_addr         = '0;
        dcache_wdata        = '0;
        dcache_rmask        = '0;
        dcache_wmask        = '0;
        lsq_wb_entry        = '0;
        wb_lsq_valid        = '0;

        // execute request if ready
        if (!lsq_empty && !dcache_resp) begin
            dcache_addr     = lsq_inst.addr;
            if (lsq_inst.committed && |(lsq_inst.wmask)) begin
                // store request, exeute on committed
                dcache_wdata    = lsq_inst.wdata;
                dcache_wmask    = lsq_inst.wmask;
            end else if (lsq_inst.ready && |(lsq_inst.rmask) && lsq_inst.rob_addr == rob_head_ptr) begin
                // load request, execute following s_mem (ready)
                dcache_rmask    = lsq_inst.rmask;
            end
        end

        // begin writeback for reads
        if (!lsq_empty && dcache_resp && |(lsq_inst.rmask)) begin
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
        //         create_lsq_entry,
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
            if (create_lsq_entry) begin
                data[tail_ptr]  <= dp_lsq_entry;
                tail_ptr        <= next_tail_ptr;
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

            if (!lsq_empty && dcache_resp) begin
                head_ptr            <= next_head_ptr;
            end

            if (flush) begin
                tail_ptr            <= lsq_flush_tail;
            end
        end

        
    end

endmodule : lsq