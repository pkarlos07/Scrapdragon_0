module s_branch
import rv32im_types::*;
(
    input   logic                       clk,
    input   logic                       rst,
    // TODO: MODIFY FETCH AND COMMIT TO CONNECT THESE PORTS
    input   logic                       br_pred, // from commit (0 for NOT TAKEN, 1 for TAKEN)
    input   logic                       br_result, // from commit (0 for NOT TAKEN, 1 for TAKEN)
    input   logic                       br_valid, // was there a valid branch this commit cycle?
    input   logic       [31:0]          br_target, 
    //input   logic       [31:0]          br_pc, // the address of the branch from commit

    //input   logic       [31:0]          pc_cur, // we will need these later, but just a basic implementation for now
    
    output  logic                       br_fetch,       // send to fetch, assert if we miss or want to change pc_next
    output  logic                       br_prediction,  // taken/not taken, is added to instr packet
    output  logic       [31:0]          br_fetch_addr,  // address to jump to
    output  logic                       flush
);
    always_ff @(posedge clk) begin
        if  (rst)   begin
            br_fetch <= '0;
            br_fetch_addr <= '0;
            br_prediction <= '0;
            flush <= 1'b1;
        end else begin
            if ((br_pred != br_result) && br_valid) begin
                br_fetch <= 1'b1;
                flush   <= 1'b1;
                br_fetch_addr <= br_target;
            end else begin
                flush <= 1'b0;
                br_fetch <= 1'b0;
            end
        end
    end
endmodule : s_branch