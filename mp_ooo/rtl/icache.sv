module instruction_cache (
    input   logic               clk,
    input   logic               rst,

    // cpu side signals, ufp -> upward facing port
    input   logic   [31:0]      ufp_addr,
    input   logic   [3:0]       ufp_rmask,
    output  logic   [31:0]      ufp_rdata,
    output  logic               ufp_resp,

    // memory side signals, dfp -> downward facing port
    output  logic   [31:0]      dram_addr,
    output  logic               dram_read,
    input   logic               dram_ready,

    input   logic   [31:0]      dram_raddr,
    input   logic   [63:0]      dram_rdata,
    input   logic               dram_rvalid
);

    logic   [31:0]  dfp_addr;
    logic           dfp_read;
    logic   [255:0] dfp_rdata;
    logic           dfp_resp;

    cache_state curr_state;
    cache_state next_state;  

    // input registers
    logic   [3:0]       rmask;
    logic   [31:0]      addr;

    // address shortcuts
    logic   [4:0]       off;
    logic   [3:0]       set;
    logic   [22:0]      tag;
    assign off = addr[4:0];
    assign set = addr[8:5];
    assign tag = addr[31:9];

    logic   [3:0]       set_reg;
    assign set_reg = (curr_state == IDLE) ? ufp_addr[8:5] : set;

    // per-way outputs
    logic   [255:0]     data_out    [4];
    logic   [22:0]      tag_out     [4];
    logic               valid_out   [4];

    // per-way inputs
    logic   [255:0]     data_din;
    logic   [22:0]      tag_din;
    logic               valid_din;

    // selection signals
    logic   [3:0]       data_csb, tag_csb, valid_csb;
    logic   [3:0]       data_web, tag_web, valid_web;

    // plru inputs
    logic   [1:0]       plru_input_way;
    logic               update_plru;

    // hit/eviction ways
    logic               hit;
    logic   [1:0]       hit_way;
    logic   [1:0]       victim_way;
    logic   [1:0]       victim_way_reg; // store victim to be handled in next state
    

    // cache data
    // generate 4 ways (each with length of num sets)
    generate for (genvar i = 0; i < 4; i++) begin : arrays
        // cache data
        mp_cache_data_array data_array (
            .clk0       (clk),
            .csb0       (data_csb[i]),
            .web0       (data_web[i]),
            .wmask0     (data_wmask[i]),
            .addr0      (set_reg),
            .din0       (data_din),
            .dout0      (data_out[i])
        );
        // cache tags
        mp_cache_tag_array tag_array (
            .clk0       (clk),
            .csb0       (tag_csb[i]),
            .web0       (tag_web[i]),
            .addr0      (set_reg),
            .din0       (tag_din),
            .dout0      (tag_out[i])
        );
        // valid tag
        sp_ff_array valid_array (
            .clk0       (clk),
            .rst0       (rst),
            .csb0       (valid_csb[i]),
            .web0       (valid_web[i]),
            .addr0      (set_reg),
            .din0       (valid_din),
            .dout0      (valid_out[i])
        );
    end endgenerate

    plru_controller plru_controller(
        .clk            (clk),
        .rst            (rst),
        .update_plru    (update_plru),
        .set            (set_reg),
        .plru_input_way (plru_input_way),
        .plru_evict_way (victim_way)
    );

    // finite state machine
    always_comb begin
        // defaults
        ufp_rdata   = '0;
        ufp_resp    = '0;

        dfp_addr    = 'x;
        dfp_read    = '0;
        data_csb    = '0;
        tag_csb     = '0;
        valid_csb   = '0;

        data_web    = '1;
        tag_web     = '1;
        valid_web   = '1;

        data_din  = '0;
        tag_din   = '0;
        valid_din = '0;

        update_plru = '0;
        plru_input_way = hit_way;


        if (|ufp_rmask) begin
            if (hit)
                // hit so combinationally assign output
                ufp_rdata       = data_dout[hit_way];
                update_plru     = '1;
                plru_input_way  = hit_way;
            else if (dram_ready) begin
                // send memory request
                ufp_rdata       = data_out[hit_way][off[4:2]*32 +: 32];;
                dram_addr       = {ufp_addr[31:5], 5'b0};
                dram_read       = '1;
            end
        end

        if (dram_rvalid) begin
            data_din = dram_rdata;
            data_web[hit_way] = '0;
            
            tag_din = tag;
            
        end

        

        unique case (curr_state)
            IDLE: begin
                if (|ufp_rmask)
                    next_state  = HIT;
            end
            HIT: begin
                if (hit) begin
                    ufp_rdata       = data_out[hit_way][off[4:2]*32 +: 32];
                    ufp_resp        = '1;
                    update_plru     = '1;
                    plru_input_way  = hit_way;
                    next_state      = IDLE;
                end else begin
                    next_state = ALLOCATE; // clean miss
                end
            end
            ALLOCATE: begin
                dfp_addr                    = {addr[31:5], 5'b0};
                dfp_read                    = '1;
                data_wmask[victim_way_reg]  = '1;
                data_din                    = dfp_rdata;
                tag_din                     = tag;
                valid_din                   = '1;
                if (dfp_resp) begin
                    data_web[victim_way_reg]    = '0;
                    tag_web[victim_way_reg]     = '0;
                    valid_web[victim_way_reg]   = '0;
                    next_state = IDLE;
                end
            end
            default: next_state = IDLE;
        endcase
    end

    // hit detection and eviction decision
    // check all four sets, store hit set
    // also determine if any empty spots to evict
    always_comb begin
        hit         = '0;
        hit_way     = '0;

        for (integer unsigned i = 0; i < 4; i++) begin
            if (valid_out[i] && (tag_out[i] == tag)) begin
                hit_way = 2'(i);
                hit     = '1;
            end
        end
    end

    // handle a cache interaction (ufp)
    always_ff @(posedge clk) begin
        if (rst) begin
            rmask   <= '0;
            addr    <= '0;
        end
        else if (ufp_rmask && !stall) begin // STALL SIGNAL HERE WHAT
            rmask   <= ufp_rmask;
            addr    <= ufp_addr;
        end

        // save plru output
        if (rst)
            victim_way_reg  <= '0;
        else if (curr_state == HIT && !(hit))
            victim_way_reg  <= victim_way;
    end

endmodule : instruction_cache