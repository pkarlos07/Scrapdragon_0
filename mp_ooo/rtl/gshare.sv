module gshare
import rv32im_types::*;
#(
    parameter   NUM_WAYS = 2,
    parameter   PHT_SIZE = 512,                         // set as double SRAM model array size (due to striping)
    parameter   PHT_BITS = $clog2(PHT_SIZE),
    parameter   GHR_SIZE = PHT_BITS                     // needed to index into pht
)
(
    input   logic                       clk,
    input   logic                       rst,
    input   logic                       flush,
    input   logic                       br_valid,                   // was there a valid branch this commit cycle?
    input   logic                       cm_br_taken,                // taken/not taken
    input   logic       [31:0]          cm_br_target,               // branch target address
    input   pht_entry_t                 cm_pht_old,                 // old pht idx and value to update
    // input   logic       [31:0]          br_pc,                   // branch pc, not used since pht idx is passed
    // pht_idx passed due to ghr changing by commit/update time

    input   logic       [31:0]          pc_cur          [NUM_WAYS], // current pc for prediction
    
    output  logic                       br_fetch,                   // send to fetch, assert if we miss or want to change pc_next
    output  logic       [31:0]          br_fetch_addr,              // address to jump to
    output  logic                       br_prediction   [NUM_WAYS], // taken/not taken
    output  pht_entry_t                 pred_pht        [NUM_WAYS]  // pht idx of predicted branch
);

    logic   [(GHR_SIZE-1):0]    global_hist_reg;                    // rolling record of recent branch outcomes

    logic   [(PHT_BITS-1):0]    cm_pht_idx;                         // index into pattern history table for training
    logic   [(PHT_BITS-1):0]    pred_pht_idx            [NUM_WAYS]; // index into pattern history table for prediction
    
    logic   [1:0]               cm_pht_din;                         // value to be stored in pht
    logic                       pht_csb                 [NUM_WAYS];

    logic   [(PHT_SIZE-1):0]    pht_valid;                          // asserts whether a given pht index is valid
    logic                       valid                   [NUM_WAYS];
    logic   [1:0]               pred_pht_dout           [NUM_WAYS];

    // intermediary values/registers used in striping algorithm
    logic   [(PHT_BITS-1):0]    raw_idx                 [NUM_WAYS];
    logic   [(PHT_BITS-1):0]    lookup_idx_q            [NUM_WAYS];
    logic                       swap_q;
    logic   [1:0]               way_dout                [NUM_WAYS];

    assign cm_pht_idx = cm_pht_old.idx;
    
    // sram can have a max of two ports, but need two ports to read ways and a write port which is 3 total ports
    // instead, use two sram arrays and stripe by pc[2] (since second way is always pc + 4)
    // pc[2] is LSB of idx, so we index into sram by idx[PHT_BITS-1:1]
    gshare_pht_data_array pattern_hist_table_0 (
        // port 0 = w (for training)
        .clk0       (clk),
        .csb0       (pht_csb[0]),
        .addr0      (cm_pht_idx[PHT_BITS-1:1]),
        .din0       (cm_pht_din),
        // port 1 = r (for prediction)
        .clk1       (clk),
        .csb1       ('0),
        .addr1      (pred_pht_idx[0][PHT_BITS-1:1]),
        .dout1      (pred_pht_dout[0])
    );
    gshare_pht_data_array pattern_hist_table_1 (
        // port 0 = w (for training)
        .clk0       (clk),
        .csb0       (pht_csb[1]),
        .addr0      (cm_pht_idx[PHT_BITS-1:1]),
        .din0       (cm_pht_din),
        // port 1 = r (for prediction)
        .clk1       (clk),
        .csb1       ('0),
        .addr1      (pred_pht_idx[1][PHT_BITS-1:1]),
        .dout1      (pred_pht_dout[1])
    );

    // sram striping signals
    always_comb begin
        pht_csb[0]  = !(br_valid && !cm_pht_idx[0]);
        pht_csb[1]  = !(br_valid && cm_pht_idx[0]);

        raw_idx[0]  = global_hist_reg ^ pc_cur[0][PHT_BITS+1 : 2];
        raw_idx[1]  = global_hist_reg ^ pc_cur[1][PHT_BITS+1 : 2];

        // ensure first way is always pc[2]==1'b0
        if (!raw_idx[0][0]) begin
            pred_pht_idx[0] = raw_idx[0];
            pred_pht_idx[1] = raw_idx[1];
        end else begin
            pred_pht_idx[0] = raw_idx[1];
            pred_pht_idx[1] = raw_idx[0];
        end
    end

    // determine if valid read and save idx
    always_ff @(posedge clk) begin
        if (rst) begin
            valid[0]   <= '0;
            valid[1]   <= '0;
            swap_q     <= '0;
            lookup_idx_q[0] <= '0;
            lookup_idx_q[1] <= '0;

        end else begin
            valid[0]   <= pht_valid[raw_idx[0]];
            valid[1]   <= pht_valid[raw_idx[1]];
            swap_q     <= raw_idx[0][0];
            lookup_idx_q[0] <= raw_idx[0];
            lookup_idx_q[1] <= raw_idx[1];
        end
    end

    // output prediction 
    always_comb begin
        way_dout[0] = swap_q ? pred_pht_dout[1] : pred_pht_dout[0];
        way_dout[1] = swap_q ? pred_pht_dout[0] : pred_pht_dout[1];
        for (integer unsigned w = 0; w < NUM_WAYS; w++) begin
            br_prediction[w]    = (valid[w])
                                ? way_dout[w][1]            // weakly taken or greater (pred >= 2'b10)
                                : 1'b0;                     // not taken by default
            pred_pht[w].counter = (valid[w])
                                ? way_dout[w]
                                : 2'b01;                    // init to weakly not taken
            pred_pht[w].idx     = lookup_idx_q[w];
        end

        br_fetch            = '0;
        br_fetch_addr       = '0;
        if (flush) begin
            br_fetch        = 1'b1;
            br_fetch_addr   = cm_br_target;
        end
    end

    // update pattern history table
    always_comb begin
        if (cm_br_taken) begin
            // branch taken
            cm_pht_din  = (cm_pht_old.counter == 2'b11) ? 2'b11 : cm_pht_old.counter + 2'b01;
        end else begin
            // branch not taken
            cm_pht_din  = (cm_pht_old.counter == 2'b00) ? 2'b00 : cm_pht_old.counter - 2'b01;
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