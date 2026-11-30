module raaft
import rv32im_types::*;
(
    input   logic                       clk,
    input   logic                       rst,
    input   logic                       raaft_dp_we,
    input   logic                       flush,

    // Dispatch ports   
    input   logic   [4:0]               dp_rd_addr,
    input   logic   [(PRF_BITS-1):0]    new_paddr,
    input   logic   [4:0]               rs1_addr, rs2_addr,
    output  logic   [(PRF_BITS-1):0]    rs1_paddr, rs2_paddr,
    output  logic                       rs1_valid, rs2_valid,

    // Commit ports
    input   logic   [4:0]               cm_rd_addr      [COMMIT_WIDTH],
    input   logic   [(PRF_BITS-1):0]    new_aaddr       [COMMIT_WIDTH],
    input   logic                       raaft_cm_we     [COMMIT_WIDTH],
    output  logic   [(PRF_BITS-1):0]    old_paddr       [COMMIT_WIDTH]
);

    raaft_entry     data        [32];
    logic   [31:0]  rs1, rs2;

    always_comb begin
        for (integer i=0; i<COMMIT_WIDTH; i++) begin
            old_paddr[i] = data[cm_rd_addr[i]].aaddr;
        end
    end

    // write new data
    always_ff @(posedge clk) begin
        // $display( "RAAFT: aaddr[30]=%d paddr[30]=%d",
        //     data[30].aaddr,
        //     data[30].paddr
        // );
        if (rst) begin
            for (integer i = 0; i < 32; i++) begin
                data[i]                     <= '0;
                data[i].valid               <= '1;
            end
        end else begin
            if (raaft_dp_we && (dp_rd_addr != 5'd0)) begin
                data[dp_rd_addr].valid      <= '0;
                data[dp_rd_addr].paddr      <= new_paddr;
            end
            for (integer i = 0; i < 32; i++) begin
                if (flush) begin
                    data[i].paddr           <= data[i].aaddr;
                end
            end
            for (integer i=0; i<COMMIT_WIDTH; i++) begin
                if (raaft_cm_we[i] && (cm_rd_addr[i] != 5'd0)) begin
                    data[cm_rd_addr[i]].valid      <= 1'b1;
                    data[cm_rd_addr[i]].aaddr      <= new_aaddr[i];
                    if (flush) // if we commit during a flush, it's still valid
                        data[cm_rd_addr[i]].paddr  <= new_aaddr[i];
                end
            end
        end
    end

    always_comb begin
        if (rst) begin
            rs1_paddr = 'x;
            rs1_valid = '0;
            rs2_paddr = 'x;
            rs2_valid = '0;
        end else begin
            rs1_paddr = data[rs1_addr].paddr;
            rs1_valid = (data[rs1_addr].valid);
            rs2_paddr = data[rs2_addr].paddr;
            rs2_valid = (data[rs2_addr].valid);
        end
    end

endmodule : raaft