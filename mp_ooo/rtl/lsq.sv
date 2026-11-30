module lsq
import rv32im_types::*;
(
    input   logic                   clk,
    input   logic                   rst,

    input   logic [($clog2(COMMIT_WIDTH)):0]  lsq_commit,           // [Integer] How many entries should be committed this cycle? (one extra bit since we need to represent 0)
    input   lsq_entry               lsq_entries     [COMMIT_WIDTH], // comitted entries
    output  logic                   lsq_full                        // Accept no more lsq entries

    output  logic   [31:0]          dcache_addr,
    output  logic   [3:0]           dcache_rmask,
    output  logic   [3:0]           dcache_wmask,
    input   logic   [31:0]          dcache_rdata,
    output  logic   [31:0]          dcache_wdata,
    input   logic                   dcache_resp,

    
);

    lsq_entry                   data            [LSQ_SIZE];     
    logic   [(LSQ_BITS-1):0]    head_ptr;                           // Points to next entry to commit
    logic   [(LSQ_BITS-1):0]    tail_ptr;                           // Points to next avaliable
    logic   [(LSQ_BITS-1):0]    next_head_ptr   [COMMIT_WIDTH+1];                      
    logic   [(LSQ_BITS-1):0]    next_tail_ptr;

    lsq_entry                   lsq_inst;                           // lsq instruction to execute
    assign lsq_inst = data[head_ptr];

    logic   lsq_empty;
    assign lsq_empty    = (tail_ptr == head_ptr);
    assign lsq_full     = (next_tail_ptr == head_ptr);

    always_comb begin
        next_head_ptr   = head_ptr
        next_tail_ptr   = (tail_ptr == LSQ_BITS'(LSQ_SIZE - 1'd1))
                     ? '0 : tail_ptr + 1'd1;
        for (integer unsigned i = 1; i < unsigned'(COMMIT_WIDTH+1); i++) begin
            next_tail_ptr[i] = (next_tail_ptr[i-1] == LSQ_BITS'(LSQ_SIZE - 1))
                    ? '0 : tail_ptr + LSQ_BITS'(i+1);
        end
    end

    always_comb begin
        // execute request if dram ready
        if (dcache_ready && !lsq_empty) begin
            dcache_addr     = lsq_inst.addr;
            dcache_wdata    = lsq_inst.wdata;
            dcache_rmask    = lsq_inst.rmask;
            dcache_wmask    = lsq_inst.wmask;
        end

        // begin writeback
        if (ufp_resp && |(lsq_inst.rmask)) begin
            
        end
    end

    // ff for editing lsq table size 
    always_ff @(posedge clk) begin
        if (rst) begin
            for (integer unsigned i = 0; i < LSQ_SIZE; i++) begin
                data[i] <= '0;
            end
            head_ptr    <= '0;
            tail_ptr    <= '0;
        end else begin
            // commit lsq_commit instructions to lsq
            for (integer unsigned i=0; i<COMMIT_WIDTH; i++) begin
                if ((i < 32'(lsq_commit)) && !lsq_full) begin
                    data[tail_ptr]  <= lsq_entries[i];
                    tail_ptr        <= next_tail_ptr[i+1];
                end
            end
        end

        // finish instruction exexuction
        if (ufp_resp) begin
            head_ptr    <= next_head_ptr;
        end
    end

endmodule : lsq