module gshare
import rv32im_types::*;
#(
    parameter   PHT_SIZE = 256,                        // set in SRAM model, must change there too
    parameter   PHT_BITS = $clog2(PHT_SIZE),
    parameter   GHR_SIZE = PHT_BITS                     // needed to index into pht
)
(
    input   logic                       clk,
    input   logic                       rst,
    input   logic                       flush,
    input   logic                       br_valid,       // was there a valid branch this commit cycle?
    input   logic                       cm_br_taken,
    input   logic       [1:0]           cm_pht_old,
    input   logic       [31:0]          cm_br_target,   // branch target address
    input   logic       [31:0]          br_pc,          // branch pc

    input   logic       [31:0]          pc_cur,         // current pc to determine prediction
    
    output  logic                       br_fetch,       // send to fetch, assert if we miss or want to change pc_next
    output  logic                       br_prediction,  // taken/not taken, is added to instr packet
    output  logic       [31:0]          br_fetch_addr,  // address to jump to
    output  logic       [1:0]           pred_pht
);

    logic   [(GHR_SIZE-1):0]    global_hist_reg;        // rolling record of recent branch outcomes

    logic   [(PHT_BITS-1):0]    cm_pht_idx;             // index into pattern history table for training
    logic   [(PHT_BITS-1):0]    pred_pht_idx;           // index into pattern history table for prediction
    
    logic   [1:0]               cm_pht_din;

    logic   [(PHT_SIZE-1):0]    pht_valid;
    logic                       valid;
    logic   [1:0]               pred_pht_dout;
    
    // not including pc[1:0] (always 0)
    assign pred_pht_idx = global_hist_reg ^ pc_cur[PHT_BITS+1 : 2];
    assign cm_pht_idx   = global_hist_reg ^ br_pc[PHT_BITS+1 : 2];

    gshare_pht_data_array pattern_hist_table (
        // port 0 = w (for training)
        .clk0       (clk),
        .csb0       (!br_valid),
        .addr0      (cm_pht_idx),
        .din0       (cm_pht_din),
        // port 1 = r (for prediction)
        .clk1       (clk),
        .csb1       ('0),
        .addr1      (pred_pht_idx),
        .dout1      (pred_pht_dout)
    );

    always_ff @(posedge clk) begin
        if (rst)
            valid   <= '0;
        else
            valid   <= pht_valid[pred_pht_idx];
    end

    // output prediction 
    always_comb begin
        br_prediction   = (valid) // valid?
                        ? pred_pht_dout[1]          // weakly taken or greater (pred >= 2'b10)
                        : 1'b0;                     // not taken by default
        pred_pht        = (valid) // valid?
                        ? pred_pht_dout
                        : 2'b01;                    // init to weakly not taken

        br_fetch            = '0;
        br_fetch_addr       = '0;
        if (flush && br_valid) begin
            br_fetch        = 1'b1;
            br_fetch_addr   = cm_br_target;
        end
    end

    // update pattern history table
    always_comb begin
        if (cm_br_taken) begin
            // branch taken
            cm_pht_din  = (cm_pht_old == 2'b11) ? 2'b11 : cm_pht_old + 2'b01;
        end else begin
            // branch not taken
            cm_pht_din  = (cm_pht_old == 2'b00) ? 2'b00 : cm_pht_old - 2'b01;
        end
    end

    // update global history register and pht valid
    always_ff @(posedge clk) begin
        if (rst) begin
            global_hist_reg         <= '0;
            pht_valid               <= '0;
        end else if (br_valid) begin
            global_hist_reg         <= {global_hist_reg[(GHR_SIZE-2):0], cm_br_taken};
            pht_valid[cm_pht_idx]   <= 1'b1;
        end
    end

endmodule : gshare