module s_mul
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
    parameter cycles = 6;

    stage_reg_t stage_buffer;

    logic   [31:0]  input_a, input_b;
    //logic           tc;     // sign control: high=signed, low=unsigned (not in sequential mul)

    logic   [63:0]  product;
    logic   [31:0]  rd_v;

    logic           start, complete;

    assign fu_ready = complete; // we accept inputs when ip is ready only (same clock cycle as below)
    always_ff @(posedge clk) begin
        start       <= complete && fu_stage_in.valid; // start as soon as we are able and get a valid instr
    end


    // input handling selection
    //      converting to unsigned for signed operations
    always_ff @(posedge clk) begin
        unique case (fu_stage_in.funct3)
            muldiv_f3_mul: begin
                // mul, signed (output lower half)
                input_a <= (fu_stage_in.rs1_v[31])
                        ? ~fu_stage_in.rs1_v + 1'b1
                        : fu_stage_in.rs1_v;
                input_b <= (fu_stage_in.rs2_v[31])
                        ? ~fu_stage_in.rs2_v + 1'b1
                        : fu_stage_in.rs2_v;
            end
            muldiv_f3_mulh: begin
                // mul, signed (output upper half)
                input_a <= (fu_stage_in.rs1_v[31])
                        ? ~fu_stage_in.rs1_v + 1'b1
                        : fu_stage_in.rs1_v;
                input_b <= (fu_stage_in.rs2_v[31])
                        ? ~fu_stage_in.rs2_v + 1'b1
                        : fu_stage_in.rs2_v;
            end
            muldiv_f3_mulhsu: begin
                // multiply, signed times unsigned (output upper half)
                //      we flip the sign of input A then set the sign properly at the output
                input_a <= (fu_stage_in.rs1_v[31])
                        ? ~fu_stage_in.rs1_v + 1'b1
                        : fu_stage_in.rs1_v;
                input_b <= fu_stage_in.rs2_v;
            end
            default: begin // mulhu
                // multiply, unsigned (output upper half)
                input_a <= fu_stage_in.rs1_v;
                input_b <= fu_stage_in.rs2_v;
            end
        endcase
    end

    // instantiate synopsis IP
    DW_mult_seq #(
        .a_width(a_width), 
        .b_width(b_width),
        .num_cyc(cycles),
        // (see table 1-6 in dw_mult_seq.pdf)
        .tc_mode(0),            // unsigned mode always, then edit the outputs
        .input_mode(1),         // registered inputs
        .output_mode(1),        // non-registered outputs
        .early_start(0)         // we want lowest critical path, and this parameter decreases clock cycles but increases critical path
    ) multiplier (
        .clk(clk),
        .rst_n(~rst), // active low
        .start(start), // high only on first cycle of operation
        .complete(complete),
        .hold(1'b0), // never stall since we have data structures to hold the result
        .a(input_a),
        .b(input_b),
        .product(product)
    );

    logic [64:0] inverse_product;
    logic sign_operation;
    assign sign_operation   = stage_buffer.rs1_v[31] ^ stage_buffer.rs2_v[31]; // sign of product is XOR of the input sign bits
    assign inverse_product  = ~product + 1'b1;

    // output handling selection
    always_comb begin
        unique case (stage_buffer.funct3) // last stage
            muldiv_f3_mul: begin
                // mul, signed (output lower half)
                rd_v = (sign_operation)
                        ? inverse_product[31:0]
                        : product[31:0];
            end
            muldiv_f3_mulh: begin
                // mul, signed (output upper half)
                rd_v = (sign_operation)
                        ? inverse_product[63:32]
                        : product[63:32];
            end
            muldiv_f3_mulhsu: begin
                // multiply, signed times unsigned (output upper half)
                //      sign of result is equal to the sign of rs1
                rd_v = (stage_buffer.rs1_v[31])
                        ? inverse_product[63:32]
                        : product[63:32];
            end
            default: begin // mulhu
                // multiply, unsigned (output upper half)
                rd_v = product[63:32];
            end
        endcase
    end


    always_ff @(posedge clk) begin
        //  $display( "MUL : a=%h b=%h product=%h start=%b complete=%b in_pc=%h stage_pc=%h out_pc=%h",
        //             input_a,
        //             input_b,
        //             product,
        //             start,
        //             complete,
        //             fu_stage_in.pc,
        //             stage_buffer.pc,
        //             fu_stage_out.pc
        //  );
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


endmodule : s_mul
