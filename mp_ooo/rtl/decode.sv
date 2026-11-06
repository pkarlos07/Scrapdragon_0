module s_decode
import rv32im_types::*;
(
    input   logic               clk,
    input   logic               rst,

    input   logic   [64:0]      ififo_data_o,
    output  logic               ififo_pop,
    input   logic               ififo_empty,

    output  stage_reg_t         id_dp_stage_reg
);
    logic mem_wait, load_stall, flush;
    assign mem_wait = '0;
    assign load_stall = '0;
    assign flush = '0;

    ififo_packet        inst_packet;
    logic   [31:0]      inst;
    logic   [31:0]      pc;
    assign inst         = ififo_data_o[63:32];
    assign pc           = ififo_data_o[31:0];

    assign ififo_pop = (ififo_empty) ? '0 : '1;

    logic   [31:0]  i_imm, s_imm, b_imm, u_imm, j_imm;
    assign i_imm  = {{21{inst[31]}}, inst[30:20]};
    assign s_imm  = {{21{inst[31]}}, inst[30:25], inst[11:7]};
    assign b_imm  = {{20{inst[31]}}, inst[7], inst[30:25], inst[11:8], 1'b0};
    assign u_imm  = {inst[31:12], 12'h000};
    assign j_imm  = {{12{inst[31]}}, inst[19:12], inst[20], inst[30:21], 1'b0};
    
    logic   [6:0]   opcode;
    logic   [2:0]   funct3;
    logic   [6:0]   funct7;
    assign opcode = inst[6:0];
    assign funct3 = inst[14:12];
    assign funct7 = inst[31:25];


    alu_ops         next_alu_op;
    branch_f3_t     next_cmp_op;
    logic   [31:0]  imm;
    logic           regf_we;
    
    alu_m1_sel_t    alu_m1_sel;
    alu_m2_sel_t    alu_m2_sel;
    //wb_mux_sel_t    wb_mux_sel;
    logic           br_en_to_rd_v, is_jump, is_branch;

    inst_type       m_inst_type;

    logic   [4:0]   rd_s, rs1_s, rs2_s;

    // selection signals
    always_comb begin
        // defaults
        imm         = '0;
        alu_m1_sel  = rs1_out;
        alu_m2_sel  = rs2_out;
        wb_mux_sel  = alu_out;
        regf_we     = 1'b0;
        rs1_s       = inst[19:15];
        rs2_s       = '0;
        next_alu_op = alu_op_add;
        next_cmp_op = branch_f3_blt;
        rd_s        = inst[11:7];
        m_inst_type = INT;
        is_jump     = '0;
        is_branch   = '0;  

        // instruction type (immediate), mux/register selection
        unique case (opcode)
            op_b_lui: begin
                imm         = u_imm;
                alu_m2_sel  = imm_out;
                regf_we     = 1'b1;
                rs1_s       = '0;
                m_inst_type = INT;
            end
            op_b_auipc: begin
                imm         = u_imm;
                alu_m1_sel  = pc_out;
                alu_m2_sel  = imm_out;
                regf_we     = 1'b1;
                rs1_s       = '0;
                m_inst_type = INT;
            end
            op_b_load: begin
                imm         = i_imm;
                alu_m2_sel  = imm_out;
                wb_mux_sel  = mem_out;
                regf_we     = 1'b1;
                m_inst_type = MEM;
            end
            op_b_store: begin
                imm         = s_imm;
                alu_m2_sel  = imm_out;
                rs2_s       = inst[24:20];
                rd_s        = '0;
                m_inst_type = MEM;
            end
            op_b_reg: begin
                imm         = '0;
                regf_we     = 1'b1;
                rs2_s       = inst[24:20];
                if (funct7 == base)
                    m_inst_type = INT;
                else if (funct7 == muldiv && funct3[2] == '0)
                    m_inst_type = MUL;
                else if (funct7 == muldiv && funct3[2] == '1)
                    m_inst_type = DIV;
            end
            op_b_imm: begin
                imm         = i_imm;
                alu_m2_sel  = imm_out;
                regf_we     = 1'b1;
                m_inst_type = INT;
            end
            op_b_jalr: begin
                imm         = i_imm;
                alu_m2_sel  = imm_out;
                regf_we     = 1'b1;
                m_inst_type = INT;
                is_jump     = 1'b1;
            end
            op_b_jal: begin
                imm         = j_imm;
                alu_m1_sel  = pc_out;
                alu_m2_sel  = imm_out;
                regf_we     = 1'b1;
                rs1_s       = '0;
                m_inst_type = INT;
                is_jump     = 1'b1;
            end
            op_b_br: begin
                imm         = b_imm;
                alu_m1_sel  = rs1_out;
                alu_m2_sel  = rs2_out;
                rs2_s       = inst[24:20];
                next_cmp_op = branch_f3_t'(funct3);
                rd_s        = '0;
                is_branch   = 1'b1;
                m_inst_type = INT;
            end
            default: begin
                imm         = '0;
            end
        endcase
  
        // alu op / cmp op selection
        br_en_to_rd_v = 1'b0;
        if (opcode == op_b_reg || opcode == op_b_imm) begin
            unique case (funct3)
                arith_f3_add:   next_alu_op = (opcode == op_b_reg && funct7[5]) ? alu_op_sub : alu_op_add; // need op_b_reg here
                arith_f3_sll:   next_alu_op = alu_op_sll;
                arith_f3_xor:   next_alu_op = alu_op_xor;
                arith_f3_sr:    next_alu_op = (funct7[5]) ? alu_op_sra : alu_op_srl;
                arith_f3_or:    next_alu_op = alu_op_or;
                arith_f3_and:   next_alu_op = alu_op_and;

                arith_f3_slt:   begin
                    next_cmp_op = branch_f3_blt;
                    br_en_to_rd_v = 1'b1; // need to signal to execute so that it doesn't have to do decoding
                end
                arith_f3_sltu:  begin
                    next_cmp_op = branch_f3_bltu;
                    br_en_to_rd_v = 1'b1;
                end
            endcase
        end
    end

    // update stage register
    always_ff @(posedge clk) begin
        if (rst || flush) begin
            // reset or flush instruction case
            id_dp_stage_reg.valid       <= '0;
        end else if (mem_wait) begin
            // hold instruction but preserve writeback values
            if (id_dp_stage_reg.valid && mm_wb_rd_s != '0) begin
                if (id_dp_stage_reg.rs1_addr == mm_wb_rd_s)
                    id_dp_stage_reg.rs1_v   <= mm_wb_rd_v;
                if (id_dp_stage_reg.rs2_addr == mm_wb_rd_s)
                    id_dp_stage_reg.rs2_v   <= mm_wb_rd_v;
            end
        end else if (load_stall) begin
            // nop (bubble)
            id_dp_stage_reg.valid       <= '0;
        end else begin
            id_dp_stage_reg.inst        <= inst;
            id_dp_stage_reg.pc          <= pc;
            id_dp_stage_reg.valid       <= '1;
            id_dp_stage_reg.rs1_addr    <= rs1_s;
            id_dp_stage_reg.rs2_addr    <= rs2_s;
            id_dp_stage_reg.rd_addr     <= rd_s;
            id_dp_stage_reg.imm         <= imm;
            id_dp_stage_reg.alu_op      <= next_alu_op;
            id_dp_stage_reg.cmp_op      <= next_cmp_op;
            id_dp_stage_reg.alu_m1_sel  <= alu_m1_sel;
            id_dp_stage_reg.alu_m2_sel  <= alu_m2_sel;
            id_dp_stage_reg.br_en_to_rd_v  <= br_en_to_rd_v;
            id_dp_stage_reg.regf_we     <= regf_we;
            id_dp_stage_reg.opcode      <= opcode;
            id_dp_stage_reg.funct3      <= funct3;
            id_dp_stage_reg.i_type      <= m_inst_type;
            id_dp_stage_reg.is_jump     <= is_jump;
            id_dp_stage_reg.is_branch   <= is_branch;
        end
    end

endmodule : s_decode