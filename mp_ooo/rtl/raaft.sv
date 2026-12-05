module raaft
import rv32im_types::*;
#(
    parameter NUM_WAYS = 2
)
(
    input   logic                       clk,
    input   logic                       rst,
    input   logic                       flush,

    // Dispatch ports   
    input   logic                       raaft_dp_we     [NUM_WAYS],
    input   logic   [4:0]               dp_rd_addr      [NUM_WAYS],
    input   logic   [(PRF_BITS-1):0]    new_paddr       [NUM_WAYS],
    input   logic   [4:0]               rs1_addr        [NUM_WAYS],
    input   logic   [4:0]               rs2_addr        [NUM_WAYS],
    output  logic   [(PRF_BITS-1):0]    rs1_paddr       [NUM_WAYS],
    output  logic   [(PRF_BITS-1):0]    rs2_paddr       [NUM_WAYS],

    // Commit ports
    input   logic   [4:0]               cm_rd_addr      [COMMIT_WIDTH],
    input   logic   [(PRF_BITS-1):0]    new_aaddr       [COMMIT_WIDTH],
    input   logic                       raaft_cm_we     [COMMIT_WIDTH],
    output  logic   [(PRF_BITS-1):0]    old_paddr       [COMMIT_WIDTH]
);

    raaft_entry     data        [32];
    logic   [31:0]  rs1         [NUM_WAYS];
    logic   [31:0]  rs2         [NUM_WAYS];

    always_comb begin
        for (integer i=0; i<COMMIT_WIDTH; i++) begin
            old_paddr[i] = data[cm_rd_addr[i]].aaddr;
            for (integer j = 0; j < i; j++) begin
                if (raaft_cm_we[j] && cm_rd_addr[j] == cm_rd_addr[i])
                    old_paddr[i] = new_aaddr[j];
            end
        end
    end

    // write new data
    always_ff @(posedge clk) begin
        // $display( "RAAFT: aaddr[9]=%d paddr[9]=%d",
        //     data[9].aaddr,
        //     data[9].paddr
        // );
        if (rst) begin
            for (integer i = 0; i < 32; i++) begin
                data[i]                     <= '0;
                // data[i].valid               <= '1;
            end
        end else begin
            if (flush) begin
                for (integer i = 0; i < 32; i++) begin
                    data[i].paddr           <= data[i].aaddr;
                end
            end
            for (integer unsigned w = 0; w < NUM_WAYS; w++) begin
                if (raaft_dp_we[w] && (dp_rd_addr[w] != 5'd0)) begin
                    data[dp_rd_addr[w]].paddr       <= new_paddr[w];
                end
            end
            for (integer i = 0; i < COMMIT_WIDTH; i++) begin
                if (raaft_cm_we[i] && (cm_rd_addr[i] != 5'd0)) begin
                    data[cm_rd_addr[i]].aaddr       <= new_aaddr[i];
                    if (flush) // if we commit during a flush, it's still valid
                        data[cm_rd_addr[i]].paddr   <= new_aaddr[i];
                end
            end
            
        end
    end

    always_comb begin
        for (integer unsigned w = 0; w < NUM_WAYS; w++) begin
            if (rst) begin
                rs1_paddr[w] = 'x;
                rs2_paddr[w] = 'x;
            end else begin
                rs1_paddr[w] = data[rs1_addr[w]].paddr;
                rs2_paddr[w] = data[rs2_addr[w]].paddr;
            end
        end
    end

endmodule : raaft