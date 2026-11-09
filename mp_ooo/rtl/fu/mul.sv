module s_div
import rv32im_types::*;
(
    input   logic               clk,
    input   logic               rst,
    input   logic               flush

    input   stage_reg_t         fu_stage_in,
    output  stage_reg_t         fu_stage_out
);
    parameter a_width = 32;
    parameter b_width = 32;
    parameter stages = 2;

    stage_reg_t stage_buffer [stages];

    logic   [31:0]  input_a, input_b;
    logic           tc;     // sign control: high=signed, low=unsigned

    logic   [63:0]  product;
    logic   [31:0]  rd_v;

    `include "DW_mult_pipe.v"

    // input handling selection
    //      converting to unsigned for signed operations
    always_comb begin
        unique case (fu_stage_in.funct3)
            muldiv_f3_mul: begin
                // mul, signed (output lower half)
                input_a = fu_stage_in.rs1_v;
                input_b = fu_stage_in.rs2_v;
                tc = '1;
            end
            muldiv_f3_mulh: begin
                // mul, signed (output upper half)
                input_a = fu_stage_in.rs1_v;
                input_b = fu_stage_in.rs2_v;
                tc = '1;
            end
            muldiv_f3_mulhsu: begin
                // multiply, signed times unsigned (output upper half)
                //      we flip the sign of input A then set the sign properly at the output
                input_a = ~fu_stage_in.rs1_v + 1'b1;
                input_b = fu_stage_in.rs2_v;
                tc = '0;
            end
            default: begin // mulhu
                // multiply, unsigned (output upper half)
                input_a = fu_stage_in.rs1_v;
                input_b = fu_stage_in.rs2_v;
                tc = '0;
            end
        endcase
    end

    // instantiate synopsis IP
    DW_mult_pipe multiplier #(
        .a_width(a_width), 
        .b_width(b_width),
        .num_stage(stages+1),
        // +1 to account for how the IP does timing (see figures 1-1 and 1-2 in dw_div_pipe.pdf)
        .stall_mode(0)      // not stallable
        ) (
        .clk(clk),
        .rst_n(~rst), // active low
        .en(1'b1), // keep high since pipelined
        .a(input_a),
        .b(input_b),
        .product(product),
        .tc(tc)
    );

    // output handling selection
    always_comb begin
        unique case (stage_buffer[stages-1].funct3) // last stage
            muldiv_f3_mul: begin
                // mul, signed (output lower half)
                rd_v = product[31:0];
            end
            muldiv_f3_mulh: begin
                // mul, signed (output upper half)
                rd_v = product[63:32];
            end
            muldiv_f3_mulhsu: begin
                // multiply, signed times unsigned (output upper half)
                //      sign of result is equal to the sign of rs1
                rd_v = stage_buffer[stages-1].rs1_v[31] ? ~product[63:32] + 1'b1 : product[63:32];
            end
            default: begin // mulhu
                // multiply, unsigned (output upper half)
                rd_v = product[63:32];
            end
        endcase
    end


    always_ff @(posedge clk) begin
        if (rst || flush) begin
            // reset or flush instruction case
            for (integer i=0; i<tages; i++) begin
                stage_buffer[i].valid = '0;
            end
            fu_stage_out.valid      <= '0;
        end else begin
            // every stage gets propogated
            stage_buffer[0]         <= fu_stage_in;
            for (integer i=0; i<stages-1; i++) begin
                stage_buffer[i+1]     <= stage_buffer[i];
            end
            fu_stage_out            <= stage_buffer[stages-1];
            fu_stage_out.rd_v       <= rd_v;
            fu_stage_out.valid      <= fu_stage_out.valid & fu_stage_out.rs1_valid & fu_stage_out.rs2_valid;
        end
    end


endmodule : s_div
