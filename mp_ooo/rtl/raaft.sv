module raaft
import rv32im_types::*;
(
    input   logic               clk,
    input   logic               rst,
    input   logic               raaft_dp_we,
    input   logic               raaft_cm_we,

    // Dispatch ports   
    input   logic   [4:0]               dp_rd_addr,
    input   logic   [(PRF_BITS-1):0]    new_paddr,
    input   logic   [4:0]               rs1_addr, rs2_addr,
    output  logic   [(PRF_BITS-1):0]    rs1_paddr, rs2_paddr,
    // output  logic                       rs1_valid, rs2_valid,

    // Commit ports
    input   logic   [4:0]               cm_rd_addr,
    input   logic   [(PRF_BITS-1):0]    new_aaddr,
    output  logic   [(PRF_BITS-1):0]    old_paddr
);

//    typedef struct packed {
//         logic                       valid;
//         logic                       aaddr;
//         logic   [(PRF_BITS-1):0]    paddr;
//     } raaft_entry; // fun name for rat + arf

    raaft_entry     data    [32];
    logic   [31:0]  rs1, rs2;

    assign old_paddr = data[cm_rd_addr].aaddr;

    // write new data
    always_ff @(posedge clk) begin
        if (rst) begin
            for (integer i = 0; i < 32; i++) begin
                data[i]         <= '0;
                data[i].valid   <= '1;
            end
        end else begin
            if (raaft_cm_we && (cm_rd_addr != 5'd0)) begin
                data[cm_rd_addr].valid      <= (new_aaddr == data[cm_rd_addr].paddr);
                data[cm_rd_addr].aaddr      <= new_aaddr;
            end
            if (raaft_dp_we && (dp_rd_addr != 5'd0)) begin
                data[dp_rd_addr].valid      <= '0;
                data[dp_rd_addr].paddr      <= new_paddr;
            end
            
        end
    end

    always_comb begin
        if (rst) begin
            rs1_paddr = 'x;
            // rs1_valid = '0;
            rs2_paddr = 'x;
            // rs2_valid = '0;
        end else begin
            rs1_paddr = data[rs1_addr].paddr;
            // rs1_valid = (data[rs1_addr].valid);
            rs2_paddr = data[rs2_addr].paddr;
            // rs2_valid = (data[rs2_addr].valid);
        end
    end

endmodule : raaft