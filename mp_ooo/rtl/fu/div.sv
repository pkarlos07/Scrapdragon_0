module s_div
import rv32im_types::*;
(
    input   logic               clk,
    input   logic               rst,
    input   logic               flush,

    input   stage_reg_t         fu_stage_in,
    output  stage_reg_t         fu_stage_out,

    output  logic               fu_ready
);
    parameter a_width = 32;
    parameter b_width = 32;
    parameter cycles = 12;

    stage_reg_t stage_buffer; // only 1 for the purposes of sequential

    logic   [31:0]  input_a, input_b;

    logic   [31:0]  quotient;
    logic   [31:0]  remainder;
    logic   [31:0]  rd_v;
    logic           div_by_0_err;
    logic           start, complete;

    assign fu_ready = complete; // we accept inputs when ip is ready only (same clock cycle as below)
    assign start    = complete && fu_stage_in.valid; // start as soon as we are able and get a valid instr

    // input handling selection
    //      converting to unsigned for signed operations
    always_comb begin
        unique case (fu_stage_in.funct3)
            muldiv_f3_div: begin
                // div, signed
                input_a = (fu_stage_in.rs1_v[31])
                        ? ~fu_stage_in.rs1_v + 1'b1
                        : fu_stage_in.rs1_v;
                input_b = (fu_stage_in.rs2_v[31])
                        ? ~fu_stage_in.rs2_v + 1'b1
                        : fu_stage_in.rs2_v;
            end
            muldiv_f3_divu: begin
                // div, unsigned
                input_a = fu_stage_in.rs1_v;
                input_b = fu_stage_in.rs2_v;
            end
            muldiv_f3_rem: begin
                // remainder, signed
                input_a = (fu_stage_in.rs1_v[31])
                        ? ~fu_stage_in.rs1_v + 1'b1
                        : fu_stage_in.rs1_v;
                input_b = (fu_stage_in.rs2_v[31])
                        ? ~fu_stage_in.rs2_v + 1'b1
                        : fu_stage_in.rs2_v;
            end
            default: begin
                // remainder, unsigned
                input_a = fu_stage_in.rs1_v;
                input_b = fu_stage_in.rs2_v;
            end
        endcase
    end

    // instantiate synopsis IP
    DW_div_seq #(
        .a_width(a_width), 
        .b_width(b_width),
        .num_cyc(cycles),
        // (see table 1-6 in dw_div_seq.pdf)
        .tc_mode(0),            // unsigned mode always, then edit the outputs
        .input_mode(1),         // registered inputs
        .output_mode(1),        // non-registered outputs
        .early_start(0)         // we want lowest critical path, and this parameter decreases clock cycles but increases critical path
    ) divider (
        .clk(clk),
        .rst_n(~rst), // active low
        .start(start), // high only on first cycle of operation
        .complete(complete),
        .hold(1'b0), // never stall since we have data structures to hold the result
        .a(input_a),
        .b(input_b),
        .quotient(quotient),
        .remainder(remainder),
        .divide_by_0(div_by_0_err)
    );

    // output handling selection
    always_comb begin
        unique case (stage_buffer.funct3) // last stage
            muldiv_f3_div: begin
                // div, signed
                if (div_by_0_err) begin
                    // RV32IM spec says div by 0 sets all bits to high
                    rd_v    = '1;
                end else if (stage_buffer.rs1_v == 32'h80000000 && stage_buffer.rs2_v == '1) begin 
                    // if a=-2^31 and b=-1, this is the only case where overflow is possible and we need to do this:
                    rd_v    = 32'h80000000; // -2^31
                end else if (stage_buffer.rs1_v[31] ^ stage_buffer.rs2_v[31]) begin 
                    // we correct for the unsigned operation by calculating the correct sign
                    //      (XOR of the sign bit of the operands) = sign bit of the quotient
                    rd_v    = ~quotient + 1'b1;
                end else begin
                    rd_v    = quotient;
                end
            end
            muldiv_f3_divu: begin
                // div, unsigned
                if (div_by_0_err) begin
                    rd_v    = '1;
                end else begin
                    rd_v    = quotient;
                end
            end
            muldiv_f3_rem: begin
                // remainder, signed
                // spec has don't cares for div by 0 for remainder, so we just don't check
                if (div_by_0_err) begin
                    rd_v = stage_buffer.rs1_v;
                end else if (stage_buffer.rs1_v == 32'h80000000 && stage_buffer.rs2_v == '1) begin 
                    // if a=-2^31 and b=-1, this is the only case where overflow is possible and we need to do this:
                    rd_v    = '0;
                end else if (stage_buffer.rs1_v[31]) begin
                    // for remainder, operand A's sign determines the output's sign
                    rd_v  = ~remainder + 1'b1;
                end else begin
                    rd_v    = remainder;
                end
                
            end
            default: begin
                // remainder, unsigned
                rd_v = div_by_0_err
                    ? stage_buffer.rs1_v
                    : remainder;
            end
        endcase
    end


    always_ff @(posedge clk) begin
        if (rst || flush) begin
            // reset or flush instruction case
            stage_buffer.valid          <= '0;
            fu_stage_out.valid          <= '0;
        end else begin
            if (complete) begin
                
                fu_stage_out                <= stage_buffer;
                fu_stage_out.rd_v           <= rd_v;
                fu_stage_out.valid          <= stage_buffer.valid && stage_buffer.rs1_valid && stage_buffer.rs2_valid;

                stage_buffer                <= fu_stage_in;
            end else begin
                fu_stage_out.valid              <= '0; // if we aren't done with an instruction, don't validate
            end
        end
    end


endmodule : s_div
