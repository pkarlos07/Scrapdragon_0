module s_mem
import rv32im_types::*;
(
    input   logic               clk,
    input   logic               rst,
    input   logic               flush,
    input   logic               load_stall,

    input   stage_reg_t         fu_stage_in,
    output  stage_reg_t         fu_stage_out,
    
    output  logic               fu_ready,

    // signals to get rob_idx (needed for lsq_idx)
    input   rob_entry           mem_rob_entry,
    output  logic   [(ROB_BITS-1):0]    mem_rob_idx,

    output  logic   [(LSQ_BITS-1):0]    mem_lsq_idx,
    output  lsq_entry                   mem_lsq_entry,
    output  logic                       mem_lsq_edit
); 
    stage_reg_t fu_stage_next;

    // all combinational logic so always ready
    assign fu_ready = '1;
    
    logic   [31:0]  addr;
    logic   [3:0]   rmask;
    logic   [3:0]   wmask;
    logic   [31:0]  wdata;
    logic           signed_load;

    /*
    Pull rob idx to get lsq idOnce load stall is done, create lsq_ x.entry
    Edit fields with stage_reg data, send edited entry w/ lsq_edit bit for lsq to handle entry update logic
    */
    
    // address and mask calculations
    always_comb begin
        addr    = (fu_stage_in.rs1_v + fu_stage_in.imm);
        wdata   = fu_stage_in.rs2_v;
        rmask   = '0;
        wmask   = '0;
        signed_load  = 1'b0;
        if (rv32i_opcode'(fu_stage_in.opcode) == op_b_load) begin
            unique case (load_f3_t'(fu_stage_in.funct3)) 
                load_f3_lb:     rmask = 4'b0001;
                load_f3_lh:     rmask = 4'b0011;
                load_f3_lw:     rmask = 4'b1111;
                load_f3_lbu: 
                    begin   
                        rmask = 4'b0001;
                        signed_load = 1'b1;
                    end
                load_f3_lhu:    
                    begin
                        rmask = 4'b0011;
                        signed_load = 1'b1;
                    end
                default:        rmask = 4'b1111;
            endcase
            wmask   = '0;
        end else if (rv32i_opcode'(fu_stage_in.opcode) == op_b_store) begin
            unique case (store_f3_t'(fu_stage_in.funct3)) 
                store_f3_sb:    wmask = 4'b0001;
                store_f3_sh:    wmask = 4'b0011;
                store_f3_sw:    wmask = 4'b1111;
                default:        wmask = 4'b1111;
            endcase
            rmask   = '0;
        end
    end

    // populate lsq entry
    always_comb begin
        mem_rob_idx                 = fu_stage_in.rob_addr;
        mem_lsq_idx                 = mem_rob_entry.lsq_idx;
        mem_lsq_entry               = '0;
        mem_lsq_entry.addr          = addr;
        mem_lsq_entry.wdata         = wdata << (8 * addr[1:0]);
        mem_lsq_entry.rmask         = rmask << addr[1:0];
        mem_lsq_entry.wmask         = wmask << addr[1:0];
        mem_lsq_entry.rd_paddr      = fu_stage_in.rd_paddr;
        mem_lsq_entry.rd_addr       = fu_stage_in.rd_addr;
        mem_lsq_entry.load_funct3   = load_f3_t'(fu_stage_in.funct3);
        mem_lsq_entry.rob_addr      = fu_stage_in.rob_addr;
        mem_lsq_entry.committed     = '0; // for stores
        mem_lsq_entry.ready         = '1; // for loads
        mem_lsq_entry.signed_load   = signed_load;

        // rvfi signals
        mem_lsq_entry.rvfi_data             = '0;
        mem_lsq_entry.rvfi_data.inst        = fu_stage_in.inst;
        mem_lsq_entry.rvfi_data.pc_rdata    = fu_stage_in.pc;
        mem_lsq_entry.rvfi_data.pc_wdata    = fu_stage_in.pc + 32'd4;
        mem_lsq_entry.rvfi_data.rs1_addr    = fu_stage_in.rs1_addr;
        mem_lsq_entry.rvfi_data.rs1_rdata   = (fu_stage_in.rs1_addr == '0)
                                            ? 32'd0 : fu_stage_in.rs1_v;
        mem_lsq_entry.rvfi_data.rd_addr     = fu_stage_in.rd_addr;
        mem_lsq_entry.rvfi_data.rd_wdata    = (fu_stage_in.rd_addr == '0)
                                            ? 32'd0 : fu_stage_in.rd_v;
        mem_lsq_entry.rvfi_data.mem_addr    = {addr[31:2], 2'b00};
        mem_lsq_entry.rvfi_data.mem_rmask   = mem_lsq_entry.rmask;
        mem_lsq_entry.rvfi_data.mem_rdata   = mem_lsq_entry.rdata;
        
        mem_lsq_edit                = fu_stage_in.valid && !rst && !flush && !load_stall;
    end

    // populate next stage reg for rvfi signals
    always_comb begin
        fu_stage_next = fu_stage_in;

        if (fu_stage_in.valid && fu_stage_in.opcode == op_b_store) begin
            fu_stage_next.mem_addr  = {addr[31:2], 2'b00};
            fu_stage_next.mem_wmask = wmask << addr[1:0];
            fu_stage_next.mem_wdata = wdata << (8 * addr[1:0]);
        end
    end
    
    always_ff @(posedge clk) begin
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

endmodule : s_mem