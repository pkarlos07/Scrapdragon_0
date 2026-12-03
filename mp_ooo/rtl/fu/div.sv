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
    parameter stages = 8;

    stage_reg_t stage_buffer [stages];

    logic   [31:0]  input_a, input_b;

    logic   [31:0]  quotient;
    logic   [31:0]  remainder;
    logic   [31:0]  rd_v;
    logic           div_by_0_err;

    assign fu_ready = '1; // unstallable so always ready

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
    DW_div_pipe #(
        .a_width(a_width), 
        .b_width(b_width),
        .num_stages(stages+1),
        // +1 to account for how the IP does timing (see figures 1-1 and 1-2 in dw_div_pipe.pdf)
        .tc_mode(0),        // unsigned mode always, then edit the outputs
        .rem_mode(1),       // remainder mode per RV32IM spec
        .stall_mode(0)      // not stallable
    ) divider (
        .clk(clk),
        .rst_n(~rst), // active low
        .en(1'b1), // keep high since pipelined
        .a(input_a),
        .b(input_b),
        .quotient(quotient),
        .remainder(remainder),
        .divide_by_0(div_by_0_err)
    );

    // output handling selection
    always_comb begin
        unique case (stage_buffer[stages-1].funct3) // last stage
            muldiv_f3_div: begin
                // div, signed
                if (div_by_0_err) begin
                    // RV32IM spec says div by 0 sets all bits to high
                    rd_v    = '1;
                end else if (stage_buffer[stages-1].rs1_v == 32'h80000000 && stage_buffer[stages-1].rs2_v == '1) begin 
                    // if a=-2^31 and b=-1, this is the only case where overflow is possible and we need to do this:
                    rd_v    = 32'h80000000; // -2^31
                end else if (stage_buffer[stages-1].rs1_v[31] ^ stage_buffer[stages-1].rs2_v[31]) begin 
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
                    rd_v = stage_buffer[stages-1].rs1_v;
                end else if (stage_buffer[stages-1].rs1_v == 32'h80000000 && stage_buffer[stages-1].rs2_v == '1) begin 
                    // if a=-2^31 and b=-1, this is the only case where overflow is possible and we need to do this:
                    rd_v    = '0;
                end else if (stage_buffer[stages-1].rs1_v[31]) begin
                    // for remainder, operand A's sign determines the output's sign
                    rd_v  = ~remainder + 1'b1;
                end else begin
                    rd_v    = remainder;
                end
                
            end
            default: begin
                // remainder, unsigned
                rd_v = div_by_0_err
                    ? stage_buffer[stages-1].rs1_v
                    : remainder;
            end
        endcase
    end


    always_ff @(posedge clk) begin
        if (rst || flush) begin
            // reset or flush instruction case
            for (integer i=0; i<stages; i++) begin
                stage_buffer[i].valid   <= '0;
            end
            fu_stage_out.valid          <= '0;
        end else begin
            // every stage gets propogated
            stage_buffer[0]             <= fu_stage_in;
            for (integer i=0; i<stages-1; i++) begin
                stage_buffer[i+1]       <= stage_buffer[i];
            end
            fu_stage_out                <= stage_buffer[stages-1];
            fu_stage_out.rd_v           <= rd_v;
            fu_stage_out.valid          <= stage_buffer[stages-1].valid && stage_buffer[stages-1].rs1_valid && stage_buffer[stages-1].rs2_valid;
        end
    end


endmodule : s_div
