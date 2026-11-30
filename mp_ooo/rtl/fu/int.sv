module s_int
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
    stage_reg_t fu_stage_next;

    logic [31:0] aluout;

    logic [31:0] rs1_v, rs2_v;
    always_comb begin
        rs1_v = fu_stage_in.rs1_v;
        rs2_v = fu_stage_in.rs2_v;
    end

    logic signed   [31:0] as;
    logic signed   [31:0] bs;
    logic unsigned [31:0] au;
    logic unsigned [31:0] bu;

    logic [31:0] a,b;

    logic br_en;

    // all combinational logic so always ready
    assign fu_ready = '1;
    // assign forwarding_broadcast_addr = fu_stage_in.rd_addr;
    // assign forwarding_broadcast_data = fu_stage_next.rd_v;

    always_comb begin
        unique case (fu_stage_in.cmp_op)
            branch_f3_beq : br_en = (au == bu);
            branch_f3_bne : br_en = (au != bu);
            branch_f3_blt : br_en = (as <  bs);
            branch_f3_bge : br_en = (as >= bs);
            branch_f3_bltu: br_en = (au <  bu);
            branch_f3_bgeu: br_en = (au >= bu);
            default       : br_en = 1'bx;
        endcase
    end

    always_comb begin // muxes
        unique case (fu_stage_in.alu_m1_sel)
            pc_out  : a = fu_stage_in.pc;
            default : a = rs1_v;
        endcase
        unique case (fu_stage_in.alu_m2_sel)
            imm_out     : b = fu_stage_in.imm;
            default     : b = rs2_v;
        endcase
    end
    assign as =   signed'(a);
    assign bs =   signed'(b);
    assign au = unsigned'(a);
    assign bu = unsigned'(b);

    always_comb begin // aluout
        unique case (fu_stage_in.alu_op)
            alu_op_add: aluout = au +   bu;
            alu_op_sll: aluout = au <<  bu[4:0];
            alu_op_sra: aluout = unsigned'(as >>> bu[4:0]);
            alu_op_sub: aluout = au -   bu;
            alu_op_xor: aluout = au ^   bu;
            alu_op_srl: aluout = au >>  bu[4:0];
            alu_op_or : aluout = au |   bu;
            alu_op_and: aluout = au &   bu;
            default   : aluout = 'x;
        endcase
    end

    always_comb begin
        fu_stage_next = fu_stage_in;
        //fu_stage_next.rd_v = aluout;
        // only validate if both registers are valid
        fu_stage_next.valid = fu_stage_in.valid & fu_stage_in.rs1_valid & fu_stage_in.rs2_valid;
        if (fu_stage_in.br_en_to_rd_v) begin
            fu_stage_next.rd_v = {31'd0, br_en};
        end else begin
            fu_stage_next.rd_v = aluout;
        end

        // branching logic
        fu_stage_next.br_taken = '0;
        fu_stage_next.br_target = '0;
        if (fu_stage_in.is_jump) begin
            fu_stage_next.br_taken = 1'b1;
            fu_stage_next.br_target = aluout & 32'hfffffffe;
            fu_stage_next.rd_v = fu_stage_in.pc + 'd4;
        end else if (fu_stage_in.is_branch) begin
            fu_stage_next.br_taken = br_en;
            fu_stage_next.br_target = (br_en) ? fu_stage_in.pc + fu_stage_in.imm : fu_stage_in.pc + 'd4;
        end
    end
    
    always_ff @(posedge clk) begin
        // $display(
        //         "INT: pc_in=%h br_target=%h a=%h b=%h",
        //         fu_stage_in.pc,
        //         fu_stage_next.br_target,
        //         a,
        //         b
        //     );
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

endmodule : s_int