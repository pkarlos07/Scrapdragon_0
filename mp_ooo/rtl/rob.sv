module rob
import rv32im_types::*;
#(
    parameter WPORTS = 5,
    parameter NUM_WAYS = 2
)
(
    input   logic                       clk,
    input   logic                       rst,
    input   logic                       flush,
    
    input   logic   [(ROB_BITS-1):0]    wb_rob_idx              [WPORTS],   // For setting ROB to done
    input   logic                       wb_rob_done             [WPORTS],
    input   rvfi_t                      wb_rvfi                 [WPORTS],
    input   logic   [31:0]              wb_rob_branch_target    [WPORTS],
    input   logic                       wb_rob_branch_taken     [WPORTS],

    input   rob_entry                   dp_rob_entry            [NUM_WAYS], // Entry created by dispatch
    input   logic                       rob_create_entry        [NUM_WAYS], // Signal from dp to create rob entry

    input   logic   [COMMIT_BITS:0]     rob_commit,                         // [Integer] How many entries should be committed this cycle? (one extra bit since we need to represent 0)
    output  rob_entry                   cm_rob_entry            [COMMIT_WIDTH], // peek at what the first COMMIT_WIDTH instructions are in the ROB

    output  logic   [(ROB_BITS-1):0]    rob_idx                 [NUM_WAYS], // Created entry idx to attach to instr packet
    output  space_t                     rob_space,                          // Accept no more rob entries
    output  logic                       rob_empty,                          // Commit no more instructions

    input   logic   [(ROB_BITS-1):0]    mem_rob_idx,
    output  rob_entry                   mem_rob_entry,

    output  logic   [(ROB_BITS-1):0]    rob_head_ptr
);

    rob_entry                   data            [ROB_SIZE];     
    logic   [(ROB_BITS-1):0]    head_ptr;                           // Points to next entry to commit
    logic   [(ROB_BITS-1):0]    tail_ptr;                           // Points to next avaliable
    logic   [(ROB_BITS-1):0]    next_head_ptr   [COMMIT_WIDTH + 1]; // head_ptr+0 = next_head_ptr[0], head_ptr+1 = next_head_ptr[1], etc
    logic   [(ROB_BITS-1):0]    next_tail_ptr   [COMMIT_WIDTH + 1]; // same as above (most entries get optimized out)

    assign mem_rob_entry = data[mem_rob_idx];

    assign rob_head_ptr = head_ptr;

    assign rob_empty    = (tail_ptr == head_ptr);
    // assign rob_space
    always_comb begin
        unique case (head_ptr)
            next_tail_ptr[1]:   rob_space = full;
            next_tail_ptr[2]:   rob_space = one_left;
            default:            rob_space = two_or_more;
        endcase
    end

    always_comb begin
        next_head_ptr[0] = head_ptr;
        next_tail_ptr[0] = tail_ptr;
        for (integer unsigned i = 1; i < unsigned'(COMMIT_WIDTH+1); i++) begin
            next_head_ptr[i] = (next_head_ptr[i - 1] == ROB_BITS'(ROB_SIZE - 1'd1))
                     ? '0 : next_head_ptr[i - 1]  + 1'd1;
            next_tail_ptr[i] = (next_tail_ptr[i - 1] == ROB_BITS'(ROB_SIZE - 1'd1))
                     ? '0 : next_tail_ptr[i - 1] + 1'd1;
        end
    end

    logic [ROB_BITS:0] rob_count;   // one extra bit so ROB_SIZE-1 fits comfortably
    always_comb begin
        if (tail_ptr >= head_ptr)
            rob_count = (ROB_BITS+1)'(tail_ptr - head_ptr);
        else
            rob_count = (ROB_BITS+1)'(unsigned'(ROB_SIZE)) - (ROB_BITS+1)'(head_ptr) + (ROB_BITS+1)'(tail_ptr);
    end
    always_comb begin
        for (integer unsigned w = 0; w < NUM_WAYS; w++) begin
            rob_idx[w]      = next_tail_ptr[w];
        end
        for (integer unsigned i = 0; i < COMMIT_WIDTH; i++) begin
            cm_rob_entry[i] = (rst || (rob_count <= (ROB_BITS+1)'(i))) ? '0 : data[next_head_ptr[i]];
        end
    end


    // ff for editing rob table size 
    always_ff @(posedge clk) begin
        // $display(
        //     "ROB:      size=%d tail=%h head=%h head_type=%2b",
        //     tail_ptr-head_ptr,
        //     tail_ptr,
        //     head_ptr,
        //     data[head_ptr].i_type
        // );

        if (rst) begin
            for (integer unsigned i = 0; i < ROB_SIZE; i++) begin
                data[i] <= '0;
            end
            head_ptr    <= '0;
            tail_ptr    <= '0;
        end else begin
            //  committing:
            for (integer unsigned i=0; i<COMMIT_WIDTH; i++) begin
                if (i < 32'(rob_commit)) begin 
                    // if we have space on the stack, and the commit stage let us release this entry
                    data[next_head_ptr[i]] <= '0;
                    head_ptr <= next_head_ptr[i+1];
                end
            end

            //  marking as correct from writeback:
            for (integer unsigned i=0; i<WPORTS; i++) begin
                if (wb_rob_done[i]) begin
                    data[wb_rob_idx[i]].done        <= 1'b1;
                    data[wb_rob_idx[i]].rvfi_data   <= wb_rvfi[i];
                    data[wb_rob_idx[i]].br_target   <= wb_rob_branch_target[i];
                    data[wb_rob_idx[i]].br_taken    <= wb_rob_branch_taken[i];
                end
            end

            // writing from dispatch (just 1 for right now, need to modify for superscalar)
            for (integer unsigned w = 0; w < NUM_WAYS; w++) begin
                if (rob_create_entry[w] && (rob_space > space_t'(w))) begin
                    data[next_tail_ptr[w]]      <= dp_rob_entry[w];
                    data[next_tail_ptr[w]].done <= '0;
                    tail_ptr                    <= next_tail_ptr[w + 1];
                end
            end

            // if we flush, overwrite the tail ptr to be at the index of the last valid instruction
            //   we get the index of the last valid instruction as head+(commits this cycle)
            if (flush) begin
                tail_ptr        <= next_head_ptr[rob_commit];
            end
        end
    end

endmodule : rob