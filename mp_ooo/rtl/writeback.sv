module s_writeback
import rv32im_types::*;
#(
    parameter FUNCTIONAL_UNITS  = 4,
    parameter BROADCAST_WIDTH   = FUNCTIONAL_UNITS,
    parameter ROB_WPORTS        = FUNCTIONAL_UNITS + 1
)
(
    //input   logic               clk,
    input   logic                               rst,
    input   logic                               flush,

    output  logic   [(BROADCAST_WIDTH-1):0]     prf_wmask,
    output  logic   [31:0]                      prf_rd_v                    [BROADCAST_WIDTH],
    output  logic   [(PRF_BITS-1):0]            prf_rd_s                    [BROADCAST_WIDTH],
    output  logic   [31:0]                      forwarding_broadcast_data   [BROADCAST_WIDTH],
    output  logic   [(PRF_BITS-1):0]            forwarding_broadcast_addr   [BROADCAST_WIDTH],

    output  logic   [(ROB_BITS-1):0]            wb_rob_idx                  [ROB_WPORTS], // For setting ROB to done
    output  logic                               wb_rob_done                 [ROB_WPORTS],
    output  logic   [31:0]                      wb_rob_branch_target        [ROB_WPORTS],
    output  logic                               wb_rob_branch_taken         [ROB_WPORTS],

    input   stage_reg_t                         fu_wb_instr                 [FUNCTIONAL_UNITS],
    input   lsq_entry                           lsq_wb_entry,
    input   logic                               wb_lsq_valid,

    output  rvfi_t                              wb_rvfi                     [ROB_WPORTS]
);
    localparam LOAD_PORT = FUNCTIONAL_UNITS;

    // used to broadcast data back
    // is the same as fu_wb_instr but uses lsq_wb_instr in place for mem since mem doesnt use prf
    stage_reg_t     broadcast_instr        [BROADCAST_WIDTH];
    stage_reg_t     lsq_wb_instr;

    logic   [31:0]  shifted_rdata;

    always_comb begin
        shifted_rdata = lsq_wb_entry.rdata >> (8 * lsq_wb_entry.addr[1:0]);

        lsq_wb_instr            =  '0;
        lsq_wb_instr.valid      = wb_lsq_valid;
        lsq_wb_instr.regf_we    = '1;
        lsq_wb_instr.rd_addr  = lsq_wb_entry.rvfi_data.rd_addr;
        lsq_wb_instr.rd_paddr = lsq_wb_entry.rd_paddr;

        // load shifts for wmask
        // TODO: CHANGE TO NOT USE RVFI DATA
        unique case (load_f3_t'(lsq_wb_entry.rvfi_data.inst[14:12]))
            load_f3_lb:  lsq_wb_instr.rd_v = {{24{shifted_rdata[7]}}, shifted_rdata[7:0]};
            load_f3_lbu: lsq_wb_instr.rd_v = {24'b0, shifted_rdata[7:0]};
            load_f3_lh:  lsq_wb_instr.rd_v = {{16{shifted_rdata[15]}}, shifted_rdata[15:0]};
            load_f3_lhu: lsq_wb_instr.rd_v = {16'b0, shifted_rdata[15:0]};
            default:     lsq_wb_instr.rd_v = lsq_wb_entry.rdata;
        endcase

        for (integer i = 0; i < FUNCTIONAL_UNITS; i++) begin
            broadcast_instr[i]  = fu_wb_instr[i];
        end
        broadcast_instr[MEM]    = lsq_wb_instr;
    end
    



    // always_ff @(posedge clk) begin
    //     for (integer i=0; i<FUNCTIONAL_UNITS; i++) begin
    //         $display(
    //             "WRITEBACK: pc_in=%h wb_rob_idx=%h wb_rob_done=%b",
    //             fu_wb_instr[i].pc,
    //             wb_rob_idx[i],
    //             wb_rob_done[i]
    //         );
    //     end
        
    // end

    // broadcast/forwarding:
    //      prf_rd_v[0] goes to forwarding_broadcast_data[0], etc
    always_comb begin
        forwarding_broadcast_addr = prf_rd_s;
        forwarding_broadcast_data = prf_rd_v;
    end

    //rob... bor... evil.. shaman... Im Healing... Financial Abundance....
    always_comb begin
        // handle rvfi signals for functional units
        for (integer i = 0; i < BROADCAST_WIDTH; i++) begin
            wb_rvfi[i]      = '0;
            if (!rst && fu_wb_instr[i].valid) begin
                wb_rvfi[i].inst = fu_wb_instr[i].inst;
                wb_rvfi[i].rs1_addr = fu_wb_instr[i].rs1_addr;
                wb_rvfi[i].rs2_addr = fu_wb_instr[i].rs2_addr;
                wb_rvfi[i].rs1_rdata = (fu_wb_instr[i].rs1_addr == 5'd0)
                        ? 32'd0 : fu_wb_instr[i].rs1_v;
                wb_rvfi[i].rs2_rdata = (fu_wb_instr[i].rs2_addr == 5'd0)
                        ? 32'd0 : fu_wb_instr[i].rs2_v;
                if (fu_wb_instr[i].regf_we && fu_wb_instr[i].rd_addr != 5'd0) begin
                    wb_rvfi[i].rd_addr  = fu_wb_instr[i].rd_addr;
                    wb_rvfi[i].rd_wdata = fu_wb_instr[i].rd_v;
                end
                wb_rvfi[i].pc_rdata = fu_wb_instr[i].pc;
                // we can assume the below since non-branch instructions will have br_taken set to 0
                wb_rvfi[i].pc_wdata = (fu_wb_instr[i].br_taken) ? fu_wb_instr[i].br_target : fu_wb_instr[i].pc + 32'd4;
                if (fu_wb_instr[i].opcode == op_b_store) begin
                    wb_rvfi[i].mem_addr  = fu_wb_instr[i].mem_addr;
                    wb_rvfi[i].mem_wmask = fu_wb_instr[i].mem_wmask;
                    wb_rvfi[i].mem_wdata = fu_wb_instr[i].mem_wdata;
                end
            end
        end
        // set rob to done for functional units
        for (integer i = 0; i < FUNCTIONAL_UNITS; i++) begin
            wb_rob_done[i] = '0;
            wb_rob_idx[i] = '0;
            wb_rob_branch_target[i] = '0;
            wb_rob_branch_taken[i]  = '0;
            if (!rst && fu_wb_instr[i].valid && !flush && (inst_type'(i) != MEM || fu_wb_instr[i].opcode == op_b_store)) begin
                wb_rob_done[i] = '1;
                wb_rob_idx[i] = fu_wb_instr[i].rob_addr;

                wb_rob_branch_target[i] = fu_wb_instr[i].br_target;
                wb_rob_branch_taken[i]  = fu_wb_instr[i].br_taken;
            end
        end

        // handle rob and rvfi signals for load port
        wb_rob_done[LOAD_PORT]          = !rst && !flush && wb_lsq_valid;
        wb_rob_idx[LOAD_PORT]           = lsq_wb_entry.rob_addr;
        wb_rob_branch_taken[LOAD_PORT]  = 1'b0;
        wb_rob_branch_target[LOAD_PORT] = '0;
        wb_rvfi[LOAD_PORT]              = '0;
        if (wb_rob_done[LOAD_PORT]) begin
            wb_rvfi[LOAD_PORT]              = lsq_wb_entry.rvfi_data;
            wb_rvfi[LOAD_PORT].mem_rdata    = lsq_wb_entry.rdata;
            wb_rvfi[LOAD_PORT].rd_wdata     = (lsq_wb_instr.rd_addr == 5'd0)
                                            ? 32'd0 : lsq_wb_instr.rd_v;
        end
    end

    // update prf
    always_comb begin
        for (integer i = 0; i < BROADCAST_WIDTH; i++) begin
            if (rst || !broadcast_instr[i].valid || flush) begin
                prf_rd_v[i]     = 'x;
                prf_rd_s[i]     = '0;
                prf_wmask[i]    = '0;
            end else begin
                prf_rd_v[i]     = broadcast_instr[i].rd_v;
                prf_rd_s[i]     = broadcast_instr[i].rd_paddr;
                prf_wmask[i]    = !rst  && broadcast_instr[i].valid
                                        && broadcast_instr[i].regf_we
                                        && (broadcast_instr[i].rd_addr != '0)
                                        && (broadcast_instr[i].rd_paddr != '0);
            end
        end
    end


endmodule : s_writeback