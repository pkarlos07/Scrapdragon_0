module s_mul
import rv32im_types::*;
(
    input   logic               clk,
    input   logic               rst,

    input   stage_reg_t         fu_stage_in,
    output  stage_reg_t         fu_stage_out
);
    parameter a_width = 32;
    parameter b_width = 32;

    logic   [63:0]  product;
    logic   [31:0]  output;
    logic           a_tc, b_tc;

    `include "DW_dp_mult_comb_function.inc"

    // instantiate synopsis IP
    assign product = DWF_dp_mult_comb (
        fu_stage_in.rs1_v,
        a_tc,
        fu_stage_in.rs2_v,
        b_tc);

    // input selection
    always_comb begin
        unique case (fu_stage_in.funct3) 
            muldiv_f3_mul: begin
                // multiply lower, signed
                a_tc  = '1;
                b_tc  = '1;
                output  = product[31:0];
            end
            muldiv_f3_mulh: begin
                // multiply high, signed
                a_tc  = '1;
                b_tc  = '1;
                output  = product[63:32];
            end
            muldiv_f3_mulhsu: begin
                // multiply high, unsigned
                a_tc  = '0;
                b_tc  = '0;
                output  = product[63:32];
            end
            muldiv_f3_mulhu: begin
                // multiply high, signed * unsigned
                a_tc  = '1;
                b_tc  = '0;
                output  = product[63:32];
            end
            default: begin
                a_tc  = '1;
                b_tc  = '1;
                output  = product[31:0];
            end
        endcase
    end


    always_ff @(posedge clk) begin
        if (rst || flush) begin
            // reset or flush instruction case
            fu_stage_out.valid      <= '0;
        end else if (load_stall) begin
            // nop (bubble)
            fu_stage_out.valid      <= '0;
        end else begin
            fu_stage_out            <= fu_stage_in;
            fu_stage_out.rd_v       <= output;
        end
    end


endmodule : s_mul
