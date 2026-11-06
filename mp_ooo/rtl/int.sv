module s_int
import rv32im_types::*;
(
    input   logic               clk,
    input   logic               rst,

    input   stage_reg_t         fu_stage_in,
    output  stage_reg_t         fu_stage_out
); 

    logic [31:0] aluout;

    logic [31:0] rs1_v, rs2_v;
    always_comb begin
        rs1_v = ex_i.rs1_v;
        rs2_v = ex_i.rs2_v;
    end

    logic signed   [31:0] as;
    logic signed   [31:0] bs;
    logic unsigned [31:0] au;
    logic unsigned [31:0] bu;

    logic [31:0] a,b;

    logic br_en;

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
        unique case (ex_i.alu_m2_sel)
            imm_out     : b = fu_stage_in.imm;
            default     : b = rs2_v;
        endcase
    end
    assign as =   signed'(a);
    assign bs =   signed'(b);
    assign au = unsigned'(a);
    assign bu = unsigned'(b);

    always_comb begin // aluout
        unique case (ex_i.aluop)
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

    logic   [3:0]   mem_rmask_reg;
    assign mem_rmask = mem_rmask_reg;
    logic   [3:0]   mem_wmask_reg;
    assign mem_wmask = mem_wmask_reg;
    logic   [31:0]  mem_addr_reg;
    assign mem_addr = mem_addr_reg;
    logic   [31:0]  mem_wdata_reg;
    assign mem_wdata = mem_wdata_reg;

    always_comb begin
        fu_stage_out.valid = fu_stage_in.valid;
        fu_stage_out.rd_v = aluout;
        fu_stage_out.rd_s = fu_stage_in.rd_s;
        fu_stage_out.regf_we = fu_stage_in.regf_we;
        if (fu_stage_in.rd_v_valid) begin
            fu_stage_out.rd_v = fu_stage_in.rd_v;
        end else if (fu_stage_in.br_en_to_rd_v) begin
            fu_stage_out.rd_v = {31'd0, br_en};
        end else begin
            fu_stage_out.rd_v = aluout;
        end
        br_taken_reg = '0;
        br_target_reg = fu_stage_in.pc + 'd4;
        if (fu_stage_in.is_control_op && fu_stage_in.valid) begin
            br_taken_reg = 1'b1;
            unique case (fu_stage_in.alu_pc_sel)
                jal : br_target_reg = (fu_stage_in.pc + fu_stage_in.j_imm) & 32'hfffffffe;
                jalr : br_target_reg = (rs1_v + fu_stage_in.i_imm) & 32'hfffffffe;
                br : begin 
                    br_target_reg = fu_stage_in.pc + fu_stage_in.b_imm;
                    br_taken_reg = br_en;
                end
                default : br_target_reg = fu_stage_in.pc + 'd4;
            endcase
        end
    end

    //forward certain items for monitor purposes:
    
    always_comb begin
        fu_stage_out = fu_stage_in;
        fu_stage_out.pc_next = br_taken ? br_target : ex_i.pc_next;
    end

endmodule : s_int