package rv32im_types;

    localparam PRF_SIZE = 80;
    localparam PRF_BITS = $clog2(PRF_SIZE);
    localparam ROB_SIZE = PRF_SIZE-32;
    localparam ROB_BITS = $clog2(ROB_SIZE);
    localparam LSQ_SIZE = 8;
    localparam LSQ_BITS = $clog2(LSQ_SIZE);
    localparam COMMIT_WIDTH = 4;
    localparam COMMIT_BITS = $clog2(COMMIT_WIDTH);

    typedef enum logic {
        rs1_out = 1'b0,
        pc_out  = 1'b1
    } alu_m1_sel_t;

    typedef enum logic {
        rs2_out = 1'b0,
        imm_out = 1'b1
    } alu_m2_sel_t;

    typedef enum logic [1:0] {
        pc_in   = 2'b00,
        br_in   = 2'b01,
        pred_in = 2'b10,
        rst_in  = 2'b11
    } pc_mux_sel_t;

    typedef enum logic [1:0] {
        full            = 2'b00,
        one_left        = 2'b01,
        two_or_more     = 2'b10,
        empty           = 2'b11
    } space_t;

    // we don't need this type since mem and int have their own writebacks
    /*typedef enum logic {
        mem_out = 1'b0,
        alu_out = 1'b1
    } wb_mux_sel_t;*/ 

        typedef enum logic [6:0] {
            op_b_lui       = 7'b0110111, // load upper immediate (U type)
            op_b_auipc     = 7'b0010111, // add upper immediate PC (U type)
            op_b_jal       = 7'b1101111, // jump and link (J type)
            op_b_jalr      = 7'b1100111, // jump and link register (I type)
            op_b_br        = 7'b1100011, // branch (B type)
            op_b_load      = 7'b0000011, // load (I type)
            op_b_store     = 7'b0100011, // store (S type)
            op_b_imm       = 7'b0010011, // arith ops with register/immediate operands (I type)
            op_b_reg       = 7'b0110011  // arith ops with register operands (R type)
        } rv32i_opcode;

        typedef enum logic [2:0] {
            arith_f3_add   = 3'b000, // check logic 30 for sub if op_reg op
            arith_f3_sll   = 3'b001,
            arith_f3_slt   = 3'b010,
            arith_f3_sltu  = 3'b011,
            arith_f3_xor   = 3'b100,
            arith_f3_sr    = 3'b101, // check logic 30 for logical/arithmetic
            arith_f3_or    = 3'b110,
            arith_f3_and   = 3'b111
        } arith_f3_t;

        typedef enum logic [2:0] {
            load_f3_lb     = 3'b000,
            load_f3_lh     = 3'b001,
            load_f3_lw     = 3'b010,
            load_f3_lbu    = 3'b100,
            load_f3_lhu    = 3'b101
        } load_f3_t;

        typedef enum logic [2:0] {
            store_f3_sb    = 3'b000,
            store_f3_sh    = 3'b001,
            store_f3_sw    = 3'b010
        } store_f3_t;

        typedef enum logic [2:0] {
            branch_f3_beq  = 3'b000,
            branch_f3_bne  = 3'b001,
            branch_f3_blt  = 3'b100,
            branch_f3_bge  = 3'b101,
            branch_f3_bltu = 3'b110,
            branch_f3_bgeu = 3'b111
        } branch_f3_t;

        typedef enum logic [2:0] {
            muldiv_f3_mul       = 3'b000,
            muldiv_f3_mulh      = 3'b001,
            muldiv_f3_mulhsu    = 3'b010,
            muldiv_f3_mulhu     = 3'b011,
            muldiv_f3_div       = 3'b100,
            muldiv_f3_divu      = 3'b101,
            muldiv_f3_rem       = 3'b110,
            muldiv_f3_remu      = 3'b111
        } muldiv_f3_t;

        typedef enum logic [6:0] {
            base            = 7'b0000000,
            variant         = 7'b0100000,
            muldiv          = 7'b0000001
        } funct7_t;

        typedef enum logic [2:0] {
            alu_op_add     = 3'b000,
            alu_op_sll     = 3'b001,
            alu_op_sra     = 3'b010,
            alu_op_sub     = 3'b011,
            alu_op_xor     = 3'b100,
            alu_op_srl     = 3'b101,
            alu_op_or      = 3'b110,
            alu_op_and     = 3'b111
        } alu_ops;

        typedef union packed {
            logic [31:0] word;

            struct packed {
                logic [11:0] i_imm;
                logic [4:0]  rs1;
                logic [2:0]  funct3;
                logic [4:0]  rd;
                rv32i_opcode opcode;
            } i_type;

            struct packed {
                logic [6:0]  funct7;
                logic [4:0]  rs2;
                logic [4:0]  rs1;
                logic [2:0]  funct3;
                logic [4:0]  rd;
                rv32i_opcode opcode;
            } r_type;

            struct packed {
                logic [11:5] imm_s_top;
                logic [4:0]  rs2;
                logic [4:0]  rs1;
                logic [2:0]  funct3;
                logic [4:0]  imm_s_bot;
                rv32i_opcode opcode;
            } s_type;

            struct packed {
                logic [31:25] imm_b_top;
                logic [4:0]  rs2;
                logic [4:0]  rs1;
                logic [2:0]  funct3;
                logic [11:7]  imm_b_bot;
                rv32i_opcode  opcode;
            } b_type;

            struct packed {
                logic [31:12] imm;
                logic [4:0]   rd;
                rv32i_opcode  opcode;
            } u_type;

            struct packed {
                logic [31:12] imm;
                logic [4:0] rd;
                rv32i_opcode opcode;
            } j_type;

        } instr_t;

    typedef enum logic [1:0] {
        INT     =   2'b00,
        MUL     =   2'b01,
        DIV     =   2'b10,
        MEM     =   2'b11
    } inst_type;

    typedef struct packed {
        logic   [8:0]   idx;
        logic   [1:0]   counter;
    } pht_entry_t;

    typedef struct packed {
        logic   [(PRF_BITS-1):0]    aaddr;
        logic   [(PRF_BITS-1):0]    paddr;
    } raaft_entry; // fun name for rat + arf

    typedef struct packed {
        logic               valid;
        logic   [31:0]      value;
    } prf_entry;
    
    typedef struct packed {
        // logic                       valid;
        // logic   [63:0]              order;
        logic   [31:0]              inst;
        logic   [4:0]               rs1_addr;
        logic   [4:0]               rs2_addr;
        logic   [31:0]              rs1_rdata;
        logic   [31:0]              rs2_rdata;
        logic   [4:0]               rd_addr;
        logic   [31:0]              rd_wdata;
        logic   [31:0]              pc_rdata;
        logic   [31:0]              pc_wdata;
        logic   [31:0]              mem_addr;
        logic   [3:0]               mem_rmask;
        logic   [3:0]               mem_wmask;
        logic   [31:0]              mem_rdata;
        logic   [31:0]              mem_wdata;
    } rvfi_t;

    typedef struct packed {
        logic                       valid;
        logic                       done;
        inst_type                   i_type;
        logic                       branch; // is this a branch instruction? (NO DECODE IN COMMIT!)           
        logic   [4:0]               rd_aaddr;
        logic   [(PRF_BITS-1):0]    rd_paddr;
        logic                       is_branch;
        logic                       is_cond_branch;
        logic                       br_prediction; // 1 for taken, 0 for not taken
        logic   [31:0]              br_target; // jump (pc) addr
        logic   [31:0]              pc;
        pht_entry_t                 pht_old; // old pattern history table value (for branch prediction)
        logic   [8:0]               pht_idx;
        logic                       br_taken; // 1 for taken, 0 for not taken
        logic   [(LSQ_BITS-1):0]    lsq_idx;    
        logic                       is_store; // commit stores but not loads
        rvfi_t                      rvfi_data;
    } rob_entry;
   
    typedef struct packed {
        logic   [31:0]              addr;
        logic   [31:0]              rdata;
        logic   [31:0]              wdata;
        logic   [3:0]               rmask;
        logic   [3:0]               wmask;
        logic                       signed_load;
        logic   [(PRF_BITS-1):0]    rd_paddr;
        logic   [4:0]               rd_addr;
        load_f3_t                   load_funct3; // needed for partial and sunigned loads (lh, lbu)
        logic                       committed;
        logic                       ready;
        logic   [(ROB_BITS-1):0]    rob_addr;
        rvfi_t                      rvfi_data;
    } lsq_entry;

    typedef struct packed {
        logic [31:0]    addr;
        logic [31:0]    wdata;
        logic [3:0]     wmask;
    } store_t;

    typedef struct packed {
        logic               br_prediction;
        pht_entry_t         pht_old;
        logic   [31:0]      inst;
        logic   [31:0]      pc;
    } ififo_packet_t;

    typedef struct packed {
        // From CPU
        logic   [31:0]      inst;
        logic   [31:0]      pc;
        logic               valid;

        // From Fetch
        logic   [4:0]       rs1_addr;
        logic   [4:0]       rs2_addr;
        logic   [4:0]       rd_addr;
        logic               br_prediction; // 1 for taken, 0 for not taken

        // From Decode
        logic   [31:0]      imm;

        alu_m1_sel_t        alu_m1_sel;
        alu_m2_sel_t        alu_m2_sel;
        pc_mux_sel_t        pc_mux_sel;
        //wb_mux_sel_t        wb_mux_sel;
        logic               br_en_to_rd_v;
        // these two are self explanatory but neccesary to avoid decoding in the functional unit
        logic               is_jump;
        logic               is_branch;
        logic               regf_we;

        alu_ops             alu_op;
        branch_f3_t         cmp_op;

        logic   [6:0]       opcode;
        logic   [2:0]       funct3;

        // From Execute
        logic   [31:0]      rd_v;
        logic   [31:0]      br_target; // jump (pc) addr
        logic               br_taken; // 1 for taken, 0 for not taken
        pht_entry_t         pht_old;   // record of branch prediction history for current pc

        // From Mem
        logic   [31:0]      mem_addr;
        logic   [31:0]      mem_wdata;
        logic   [3:0]       mem_wmask;
        logic   [3:0]       mem_rmask;
        logic   [31:0]      mem_rdata;

        // From Dispatch
        logic   [31:0]              rs1_v;
        logic   [(PRF_BITS-1):0]    rs1_paddr;
        logic                       rs1_valid;
        logic                       rs1_rdy;
        logic   [31:0]              rs2_v;
        logic   [(PRF_BITS-1):0]    rs2_paddr;
        logic                       rs2_valid;
        logic                       rs2_rdy;
        logic   [(PRF_BITS-1):0]    rd_paddr;
        logic   [(ROB_BITS-1):0]    rob_addr;
        inst_type                   i_type;
    } stage_reg_t;

endpackage