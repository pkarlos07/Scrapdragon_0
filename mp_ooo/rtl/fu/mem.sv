module s_mem
import rv32im_types::*;
(
    input   logic               clk,
    input   logic               rst,
    input   logic               flush,
    input   logic               load_stall,

    input   stage_reg_t         fu_stage_in,
    output  stage_reg_t         fu_stage_out,

    output  logic               fu_ready
); 
    // START ADDR CALC

    // all combinational logic so always ready
    assign fu_ready = '1;

    stage_reg_t fu_stage_next;

    always_comb begin
        fu_stage_next = '0; // TODO: MODIFY THIS
    end
    
    always_ff @(posedge clk) begin
        if (rst || flush) begin
            // reset or flush instruction case
            fu_stage_out.valid       <= '0;
        end else if (load_stall) begin
            // nop (bubble)
            fu_stage_out.valid       <= '0;
        end else begin
            fu_stage_out <= fu_stage_next;
        end
    end

endmodule : s_mem