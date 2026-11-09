module rob
import rv32im_types::*;
#(
    parameter WPORTS = 4
)
(
    input   logic           clk,
    input   logic           rst,
    
    input   logic           rob_commit,         // Signal from commit to return rob entry
    input   logic           rob_create_entry,    // Signal from dp to create rob entry
    input   logic [(ROB_BITS-1):0] wb_rob_idx   [WPORTS], // For setting ROB to done
    input   logic           wb_rob_done         [WPORTS],
    input   rvfi_t          wb_rvfi             [WPORTS],

    input   rob_entry       dp_rob_entry,   // Entry created in rob
    output  rob_entry       cm_rob_entry,
    output  rob_entry       peek_rob_entry,
    output  logic [(ROB_BITS-1):0] rob_idx,     // Created entry idx to attach to instr packet
    output  logic           rob_full,           // Accept no more rob entries
    output  logic           rob_empty           // Commit no more instructions
);

    rob_entry               data [ROB_SIZE];     
    logic   [(ROB_BITS-1):0]    head_ptr; // Points to next entry to commit
    logic   [(ROB_BITS-1):0]    tail_ptr; // Points to next avaliable
    logic   [(ROB_BITS-1):0]    next_head_ptr;
    logic   [(ROB_BITS-1):0]    next_tail_ptr;

    assign rob_empty    = (tail_ptr == head_ptr);
    assign rob_full     = (next_tail_ptr == head_ptr);

    assign next_head_ptr = (head_ptr == ROB_BITS'(ROB_SIZE - 1))
                     ? '0 : head_ptr + ROB_BITS'(1);

    assign next_tail_ptr = (tail_ptr == ROB_BITS'(ROB_SIZE - 1))
                     ? '0 : tail_ptr + ROB_BITS'(1);

    assign rob_idx = tail_ptr;
    assign peek_rob_entry = (rst || rob_empty) ? '0 : data[head_ptr];
    assign cm_rob_entry   = peek_rob_entry;


    // ff for editing rob table size 
    always_ff @(posedge clk) begin
        if (rst) begin
            for (integer i = 0; i < ROB_SIZE; i++) begin
                data[i] <= '0;
            end
            head_ptr    <= '0;
            tail_ptr    <= '0;
        end else begin
            if (!rob_full && rob_create_entry) begin
                data[tail_ptr]  <= dp_rob_entry;
                data[tail_ptr].done <= '0;
                tail_ptr        <= next_tail_ptr;
            end
            if (rob_commit && !rob_empty) begin
                head_ptr        <= next_head_ptr;
            end
            // set as many as FU instructions as done
            for (integer i = 0; i < WPORTS; i++) begin
                if (wb_rob_done[i]) begin
                    data[wb_rob_idx[i]].done <= 1'b1;
                    data[wb_rob_idx[i]].rvfi_data <= wb_rvfi[i];
                end
            end
        end
    end

endmodule : rob