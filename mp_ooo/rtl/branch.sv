module s_branch
import rv32im_types::*;
(
    input   logic                       clk,
    // input   logic                       rst,
    input   logic                       flush,
    input   logic                       br_valid, // was there a valid branch this commit cycle?
    input   logic       [31:0]          cm_br_target, 
    //input   logic       [31:0]          br_pc, // the address of the branch from commit

    //input   logic       [31:0]          pc_cur, // we will need these later, but just a basic implementation for now
    
    output  logic                       br_fetch,       // send to fetch, assert if we miss or want to change pc_next
    output  logic                       br_prediction,  // taken/not taken, is added to instr packet
    output  logic       [31:0]          br_fetch_addr   // address to jump to
);
    // right now we always don't take
    always_ff @(posedge clk) begin
        br_fetch <= '0;
        br_fetch_addr <= '0;
        br_prediction <= '0;
        if (flush && br_valid) begin
            br_fetch <= 1'b1;
            br_fetch_addr <= cm_br_target;
        end
    end
endmodule : s_branch