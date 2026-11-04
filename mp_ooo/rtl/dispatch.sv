module s_dispatch
import rv32im_types::*;

(
    input                               clk,
    input                               reset,

    input   stage_reg_t                 id_dp_stage_reg,
    output  stage_reg_t                 dp_is_stage_reg,

    // raaft ports
    input   logic   [(PRF_BITS-1):0]    raaft_rs1_paddr, raaft_rs2_paddr,
    input   logic                       raaft_rs1_valid, raaft_rs2_valid,

    output  logic   [4:0]               raaft_dp_rd_addr,
    output  logic   [(PRF_BITS-1):0]    raaft_new_paddr,
    output  logic   [4:0]               raaft_rs1_addr, raaft_rs2_addr,

    // prf ports
    input   logic   [(BITS-1):0]        prf_new_paddr,
    input   logic   [31:0]              prf_rs1_v, prf_rs2_v

    output  logic                       prf_alloc,
    output  logic   [(BITS-1):0]        prf_rs1_s, prf_rs2_s,
);

    always_comb begin
        if (id_dp_stage_reg.valid) begin
            // prf inputs
            // get new prf entry (for rd)
            prf_alloc   = '1;
            // get reg values (for rs1/rs2)
            prf_rs1_s   = raaft_rs1_addr;
            prf_rs2_s   = raaft_rs2_addr;

            // raaft inputs
            // store new prf entry in raaft (for rd)
            raaft_new_paddr     = prf_new_paddr;
            raaft_dp_rd_addr    = id_dp_stage_reg.rd_addr;
            // get physical address (for rs1/rs2)
            raaft_rs1_addr      = id_dp_stage_reg.rs1_addr;
            raaft_rs2_addr      = id_dp_stage_reg.rs2_addr;
            
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            dp_is_stage_reg             <= '0;
        end else begin
            dp_is_stage_reg             <= id_dp_stage_reg;

            dp_is_stage_reg.rs1_v       <= prf_rs1_v;
            dp_is_stage_reg.rs2_v       <= prf_rs2_v;
            dp_is_stage_reg.rd_paddr    <= prf_new_paddr;
            dp_is_stage_reg.rs1_rdy     <= '0;
            dp_is_stage_reg.rs2_rdy     <= '0;
            dp_is_stage_reg.rob_addr    <= '0; // CHANGE ME
        end
    end

endmodule : s_dispatch