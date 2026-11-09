module rob
import rv32im_types::*;
#(
    parameter ROB_SIZE = 64,
    parameter ROB_BITS = $clog2(ROB_SIZE)
)
(
    input   logic           clk,
    input   logic           rst,
    
    input   logic           rob_commit,         // Signal from commit to return rob entry
    input   logic           rob_create_entry,    // Signal from dp to create rob entry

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

    assign rob_empty    = (!rst && (tail_ptr == head_ptr));
    assign rob_full     = (!rst && (tail_ptr + '1 == head_ptr));


    // ff for editing rob table size 
    always_ff @(posedge clk) begin
        if (rst) begin
            head_ptr    <= '0;
            tail_ptr    <= '0;
        end else begin
            if (!rob_full && rob_create_entry) begin
                data[tail_ptr]  <= dp_rob_entry;
                rob_idx         <= tail_ptr;
                tail_ptr        <= (tail_ptr + '1) % ROB_SIZE;
            end
            if (rob_commit && !rob_empty) begin
                cm_rob_entry    <= data[head_ptr];
                head_ptr        <= (head_ptr + '1) % ROB_SIZE;
            end
        end
    end

    always_ff @(posedge clk) begin 
        if (rob_empty) begin
            peek_rob_entry <= '0;
        end else begin
            peek_rob_entry <= data[head_ptr];
        end
    end

endmodule : rob