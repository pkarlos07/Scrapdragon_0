module s_decode
import rv32im_types::*;
#(
    parameter NUM_WAYS = 2
)
(
    input   logic               clk,
    input   logic               rst, flush,

    input   ififo_packet_t      ififo_data_o        [NUM_WAYS], 
    output  logic   [NUM_WAYS-1:0]  ififo_pop_amount,           
    input   space_t             ififo_space,                    

    input   space_t             dispatch_stall,                 

    output  stage_reg_t         id_dp_instr         [NUM_WAYS]
);

    logic   [31:0]      inst    [NUM_WAYS];
    logic   [31:0]      pc      [NUM_WAYS];
    assign inst[0]         = ififo_data_o[0].inst;
    assign pc[0]           = ififo_data_o[0].pc;
    assign inst[1]         = ififo_data_o[1].inst;
    assign pc[1]           = ififo_data_o[1].pc;

    always_comb begin
        if (rst || flush ||
            (id_dp_instr[0].valid && dispatch_stall == full)) begin
            ififo_pop_amount = '0;
        end else if (id_dp_instr[1].valid && dispatch_stall == one_left) begin
            ififo_pop_amount = NUM_WAYS'(ififo_space != empty);
        end else begin
            ififo_pop_amount = (ififo_space == empty) ? '0 : NUM_WAYS'(ififo_space);
        end
    end

    logic   [31:0]  i_imm   [NUM_WAYS];
    logic   [31:0]  s_imm   [NUM_WAYS];
    logic   [31:0]  b_imm   [NUM_WAYS]; 
    logic   [31:0]  u_imm   [NUM_WAYS]; 
    logic   [31:0]  j_imm   [NUM_WAYS];
    always_comb begin
        for (integer unsigned w=0; w<NUM_WAYS; w++) begin
            i_imm[w]  = {{21{inst[w][31]}}, inst[w][30:20]};
            s_imm[w]  = {{21{inst[w][31]}}, inst[w][30:25], inst[w][11:7]};
            b_imm[w]  = {{20{inst[w][31]}}, inst[w][7], inst[w][30:25], inst[w][11:8], 1'b0};
            u_imm[w]  = {inst[w][31:12], 12'h000};
            j_imm[w]  = {{12{inst[w][31]}}, inst[w][19:12], inst[w][20], inst[w][30:21], 1'b0};
        end
    end
    
    logic   [6:0]   opcode  [NUM_WAYS];
    logic   [2:0]   funct3  [NUM_WAYS];
    logic   [6:0]   funct7  [NUM_WAYS];
    always_comb begin
        for (integer unsigned w=0; w<NUM_WAYS; w++) begin
            opcode[w] = inst[w][6:0];
            funct3[w] = inst[w][14:12];
            funct7[w] = inst[w][31:25];
        end
    end


    alu_ops         next_alu_op     [NUM_WAYS];
    branch_f3_t     next_cmp_op     [NUM_WAYS];
    logic   [31:0]  imm             [NUM_WAYS];
    logic           regf_we         [NUM_WAYS];
    
    alu_m1_sel_t    alu_m1_sel      [NUM_WAYS];
    alu_m2_sel_t    alu_m2_sel      [NUM_WAYS];
    logic           br_en_to_rd_v   [NUM_WAYS]; 
    logic           is_jump         [NUM_WAYS];
    logic           is_branch       [NUM_WAYS];

    inst_type       m_inst_type     [NUM_WAYS];

    logic   [4:0]   rd_s            [NUM_WAYS];
    logic   [4:0]   rs1_s           [NUM_WAYS];
    logic   [4:0]   rs2_s           [NUM_WAYS];

    // selection signals
    always_comb begin
        for (integer unsigned w=0; w<NUM_WAYS; w++) begin
            // defaults
            imm[w]         = '0;
            alu_m1_sel[w]  = rs1_out;
            alu_m2_sel[w]  = rs2_out;
            regf_we[w]     = 1'b0;
            rs1_s[w]       = inst[w][19:15];
            rs2_s[w]       = '0;
            next_alu_op[w] = alu_op_add;
            next_cmp_op[w] = branch_f3_blt;
            rd_s[w]        = inst[w][11:7];
            m_inst_type[w] = INT;
            is_jump[w]     = '0;
            is_branch[w]   = '0;  

            // instruction type (immediate), mux/register selection
            unique case (opcode[w])
                op_b_lui: begin
                    imm[w]         = u_imm[w];
                    alu_m2_sel[w]  = imm_out;
                    regf_we[w]     = 1'b1;
                    rs1_s[w]       = '0;
                    m_inst_type[w] = INT;
                end
                op_b_auipc: begin
                    imm[w]         = u_imm[w];
                    alu_m1_sel[w]  = pc_out;
                    alu_m2_sel[w]  = imm_out;
                    regf_we[w]     = 1'b1;
                    rs1_s[w]       = '0;
                    m_inst_type[w] = INT;
                end
                op_b_load: begin
                    imm[w]         = i_imm[w];
                    alu_m2_sel[w]  = imm_out;
                    regf_we[w]     = 1'b1;
                    m_inst_type[w] = MEM;
                end
                op_b_store: begin
                    imm[w]         = s_imm[w];
                    alu_m2_sel[w]  = imm_out;
                    rs2_s[w]       = inst[w][24:20];
                    rd_s[w]        = '0;
                    m_inst_type[w] = MEM;
                end
                op_b_reg: begin
                    imm[w]         = '0;
                    regf_we[w]     = 1'b1;
                    rs2_s[w]       = inst[w][24:20];
                    if (funct7[w] == base)
                        m_inst_type[w] = INT;
                    else if (funct7[w] == muldiv && funct3[w][2] == '0)
                        m_inst_type[w] = MUL;
                    else if (funct7[w] == muldiv && funct3[w][2] == '1)
                        m_inst_type[w] = DIV;
                end
                op_b_imm: begin
                    imm[w]         = i_imm[w];
                    alu_m2_sel[w]  = imm_out;
                    regf_we[w]     = 1'b1;
                    m_inst_type[w] = INT;
                end
                op_b_jalr: begin
                    imm[w]         = i_imm[w];
                    alu_m2_sel[w]  = imm_out;
                    regf_we[w]     = 1'b1;
                    m_inst_type[w] = INT;
                    is_jump[w]     = 1'b1;
                end
                op_b_jal: begin
                    imm[w]         = j_imm[w];
                    alu_m1_sel[w]  = pc_out;
                    alu_m2_sel[w]  = imm_out;
                    regf_we[w]     = 1'b1;
                    rs1_s[w]       = '0;
                    m_inst_type[w] = INT;
                    is_jump[w]     = 1'b1;
                end
                op_b_br: begin
                    imm[w]         = b_imm[w];
                    alu_m1_sel[w]  = rs1_out;
                    alu_m2_sel[w]  = rs2_out;
                    rs2_s[w]       = inst[w][24:20];
                    next_cmp_op[w] = branch_f3_t'(funct3[w]);
                    rd_s[w]        = '0;
                    is_branch[w]   = 1'b1;
                    m_inst_type[w] = INT;
                end
                default: begin
                    imm[w]         = '0;
                end
            endcase
    
            // alu op / cmp op selection
            br_en_to_rd_v[w] = 1'b0;
            if (opcode[w] == op_b_reg || opcode[w] == op_b_imm) begin
                unique case (funct3[w])
                    arith_f3_add:   next_alu_op[w] = (opcode[w] == op_b_reg && funct7[w][5]) ? alu_op_sub : alu_op_add; // need op_b_reg here
                    arith_f3_sll:   next_alu_op[w] = alu_op_sll;
                    arith_f3_xor:   next_alu_op[w] = alu_op_xor;
                    arith_f3_sr:    next_alu_op[w] = (funct7[w][5]) ? alu_op_sra : alu_op_srl;
                    arith_f3_or:    next_alu_op[w] = alu_op_or;
                    arith_f3_and:   next_alu_op[w] = alu_op_and;

                    arith_f3_slt:   begin
                        next_cmp_op[w] = branch_f3_blt;
                        br_en_to_rd_v[w] = 1'b1; // need to signal to execute so that it doesn't have to do decoding
                    end
                    arith_f3_sltu:  begin
                        next_cmp_op[w] = branch_f3_bltu;
                        br_en_to_rd_v[w] = 1'b1;
                    end
                endcase
            end
        end
    end

    // update stage register
    stage_reg_t id_dp_instr_next    [NUM_WAYS];
    always_comb begin
        id_dp_instr_next[0] = id_dp_instr[0];
        id_dp_instr_next[1] = id_dp_instr[1];
        id_dp_instr_next[0].valid       = (ififo_space != empty);
        id_dp_instr_next[1].valid       = (ififo_space != empty) && (ififo_space != one_left);
        for (integer unsigned w=0; w<NUM_WAYS; w++) begin
            id_dp_instr_next[w].inst        = inst[w];
            id_dp_instr_next[w].pc          = pc[w];
            id_dp_instr_next[w].rs1_addr    = rs1_s[w];
            id_dp_instr_next[w].rs2_addr    = rs2_s[w];
            id_dp_instr_next[w].rd_addr     = rd_s[w];
            id_dp_instr_next[w].imm         = imm[w];
            id_dp_instr_next[w].alu_op      = next_alu_op[w];
            id_dp_instr_next[w].cmp_op      = next_cmp_op[w];
            id_dp_instr_next[w].alu_m1_sel  = alu_m1_sel[w];
            id_dp_instr_next[w].alu_m2_sel  = alu_m2_sel[w];
            id_dp_instr_next[w].br_en_to_rd_v  = br_en_to_rd_v[w];
            id_dp_instr_next[w].regf_we     = regf_we[w];
            id_dp_instr_next[w].opcode      = opcode[w];
            id_dp_instr_next[w].funct3      = funct3[w];
            id_dp_instr_next[w].i_type      = m_inst_type[w];
            id_dp_instr_next[w].is_jump     = is_jump[w];
            id_dp_instr_next[w].is_branch   = is_branch[w];
            id_dp_instr_next[w].br_prediction = ififo_data_o[w].br_prediction;
            id_dp_instr_next[w].pht_old     = ififo_data_o[w].pht_old;
        end
    end
    always_ff @(posedge clk) begin
        // $display(
        //         "DECODE  : dispatch_stall=%b addr=%h addr_out=%h",
        //         dispatch_stall,
        //         pc,
        //         id_dp_instr.pc
        //     );
        if (rst || flush) begin
            // reset or flush instruction case
            id_dp_instr[0]             <= '0;
            id_dp_instr[1]             <= '0;
        end else if (id_dp_instr[0].valid && dispatch_stall == full) begin
            // stalling everything
            id_dp_instr[0]             <= id_dp_instr[0];
            id_dp_instr[1]             <= id_dp_instr[1];
        end else if (id_dp_instr[1].valid && dispatch_stall == one_left) begin
            // stalling half (we have to re-arrange)
            id_dp_instr[0]             <= id_dp_instr[1];
            id_dp_instr[1]             <= id_dp_instr_next[0];
        end else begin
            // if we don't have to stall either
            id_dp_instr[0]             <= id_dp_instr_next[0];
            id_dp_instr[1]             <= id_dp_instr_next[1];
        end
    end

endmodule : s_decode