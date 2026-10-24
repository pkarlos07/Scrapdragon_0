module cache (
    input   logic               clk,
    input   logic               rst,

    // cpu side signals, ufp -> upward facing port
    input   logic   [31:0]      ufp_addr,
    input   logic   [3:0]       ufp_rmask,
    input   logic   [3:0]       ufp_wmask,
    output  logic   [31:0]      ufp_rdata,
    input   logic   [31:0]      ufp_wdata,
    output  logic               ufp_resp,

    // memory side signals, dfp -> downward facing port
    output  logic   [31:0]      dram_addr,
    output  logic               dram_read,
    output  logic               dram_write,
    output  logic   [63:0]      dram_wdata,
    input   logic               dram_ready,

    input   logic   [31:0]      dram_raddr,
    input   logic   [63:0]      dram_rdata,
    input   logic               dram_rvalid
);

    logic   [31:0]  dfp_addr;
    logic           dfp_read;
    logic           dfp_write;
    logic   [255:0] dfp_rdata;
    logic   [255:0] dfp_wdata;
    logic           dfp_resp;

    cache_state curr_state;
    cache_state next_state;  

    // input registers
    logic   [3:0]       rmask;
    logic   [3:0]       wmask;
    logic   [31:0]      wdata;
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
    logic               dirty_out   [4];

    // per-way inputs
    logic   [31:0]      data_wmask  [4];
    logic   [255:0]     data_din;
    logic   [22:0]      tag_din;
    logic               valid_din;
    logic               dirty_din;

    // selection signals
    logic   [3:0]       data_csb, tag_csb, valid_csb, dirty_csb;
    logic   [3:0]       data_web, tag_web, valid_web, dirty_web;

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
        // dirty bits
        sp_ff_array dirty_array (
            .clk0       (clk),
            .rst0       (rst),
            .csb0       (dirty_csb[i]),
            .web0       (dirty_web[i]),
            .addr0      (set_reg),
            .din0       (dirty_din),
            .dout0      (dirty_out[i])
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
        next_state  = curr_state;

        ufp_rdata   = '0;
        ufp_resp    = '0;

        dfp_addr    = 'x;
        dfp_read    = '0;
        dfp_write   = '0;
        dfp_wdata   = 'x;

        data_csb    = '0;
        tag_csb     = '0;
        valid_csb   = '0;
        dirty_csb   = '0;

        data_web    = '1;
        tag_web     = '1;
        valid_web   = '1;
        dirty_web   = '1;

        data_din  = '0;
        tag_din   = '0;
        valid_din = '0;
        dirty_din = '0;

        for (integer i = 0; i < 4; i++) begin
            data_wmask[i] = '0;
        end

        update_plru = '0;
        plru_input_way = hit_way;

        unique case (curr_state)
            IDLE: begin
                if (|ufp_rmask || |ufp_wmask)
                    next_state  = HIT;
            end
            HIT: begin
                if (hit) begin
                    ufp_rdata   = data_out[hit_way][off[4:2]*32 +: 32];
                    ufp_resp    = '1;
                    
                    if (|wmask) begin
                        dirty_web[hit_way]          = '0;
                        dirty_din                   = '1;
                        data_web[hit_way]           = '0;
                        data_wmask[hit_way]         = 32'(wmask) << (off[4:2] * 4);
                        data_din[off[4:2]*32 +: 32] = wdata;
                    end

                    update_plru     = '1;
                    plru_input_way  = hit_way;
                    next_state      = IDLE;
                end else if (valid_out[victim_way] && dirty_out[victim_way]) begin
                    next_state = WRITEBACK; // dirty miss
                end else begin
                    next_state = ALLOCATE; // clean miss
                end

            end
            WRITEBACK: begin
                dfp_write   = '1;
                dfp_addr    = {tag_out[victim_way_reg], set, 5'b0};
                dfp_wdata   = data_out[victim_way_reg];
                if (dfp_resp)
                    next_state = ALLOCATE;

            end
            ALLOCATE: begin
                dfp_addr                    = {addr[31:5], 5'b0};
                dfp_read                    = '1;
                data_wmask[victim_way_reg]  = '1;
                data_din                    = dfp_rdata;
                tag_din                     = tag;
                valid_din                   = '1;
                dirty_din                   = '0;
                if (dfp_resp) begin
                    data_web[victim_way_reg]    = '0;
                    tag_web[victim_way_reg]     = '0;
                    valid_web[victim_way_reg]   = '0;
                    dirty_web[victim_way_reg]   = '0;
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
            wmask   <= '0;
            wdata   <= '0;
            addr    <= '0;
        end
        else if (curr_state == IDLE && (|ufp_rmask || |ufp_wmask)) begin
            rmask   <= ufp_rmask;
            wmask   <= ufp_wmask;
            wdata   <= ufp_wdata;
            addr    <= ufp_addr;
        end

        // save plru output
        if (rst)
            victim_way_reg  <= '0;
        else if (curr_state == HIT && !(hit))
            victim_way_reg  <= victim_way;
    end

    // state machine iteration
    always_ff @(posedge clk) begin
        if (rst)
            curr_state <= IDLE;
        else
            curr_state <= next_state;
    end

endmodule


// controller to manage plru logic
module plru_controller
(
    input   logic           clk,
    input   logic           rst,
    input   logic           update_plru,

    input   logic   [3:0]   set,

    input   logic   [1:0]   plru_input_way,
    output  logic   [1:0]   plru_evict_way
);

    logic           plru_web;
    logic   [2:0]   plru_din;
    logic   [2:0]   plru_data;

    assign plru_web = !update_plru;

    sp_ff_array #(
        .WIDTH      (3)
    ) lru_array (
        .clk0       (clk),
        .rst0       (rst),
        .csb0       ('0),
        .web0       (plru_web),
        .addr0      (set),
        .din0       (plru_din),
        .dout0      (plru_data)
    );

    // find block to evict
    always_comb begin
        // 01|23 (bit 0)
        plru_evict_way[1] = !plru_data[0];
        // 0|1 || 2|3
        plru_evict_way[0] = (plru_data[0]) ? !plru_data[1] : !plru_data[2];

        // update plru array
        plru_din[0] = plru_input_way[1];
        plru_din[1] = (plru_input_way[1]) ? plru_data[1] : plru_input_way[0];
        plru_din[2] = (plru_input_way[1]) ? plru_input_way[0] : plru_data[2];
    end

endmodule : plru_controller



module cacheline_adapter
(
    input   logic               clk,
    input   logic               rst,
    
    // adapter signals
    input   logic   [31:0]      dfp_addr,
    input   logic               dfp_read,
    input   logic               dfp_write,
    output  logic   [255:0]     dfp_rdata,
    input   logic   [255:0]     dfp_wdata,
    output  logic               dfp_resp

    // physical signals
    output  logic   [31:0]      dram_addr,
    output  logic               dram_read,
    output  logic               dram_write,
    output  logic   [63:0]      dram_wdata,
    input   logic               dram_ready,

    input   logic   [31:0]      dram_raddr,
    input   logic   [63:0]      dram_rdata,
    input   logic               dram_rvalid

);

    cacheline_adapter_state state;
    cacheline_adapter_state next_state;

    logic   [1:0]   counter;
    assign counter = '0;

    logic   [31:0]  next_addr;
    logic   [255:0] read_register;

    always_comb begin

        dram_addr = dfp_addr;
        dram_raddr = dfp_addr;

        dram_read = dfp_read;
        dram_write = dfp_write;

        next_addr = dfp_addr + (32'd64 * counter);
        



        // unique case (state)
        //     IDLE: begin
        //         next_state = IDLE;
        //         if (dfp_read)
        //             next_state = READ;
        //         if (dfp_write)
        //             next_state = WRITE;
        //     end
        //     READ: begin

        //     end
        //     WRITE:
        //     default: next_state = IDLE;
        // endcase
        
    end


    always_ff @(posedge clk) begin

        if (dram_rvalid) begin
            read_register[63*counter + 63: 63*counter]
        end

        // unique case (state)
        //     IDLE : begin
        //         counter     <= '0;
        //     end
        //     READ : begin
                
        //     end
        //     WRITE : begin
        //     end
        // endcase

        // if (counter == 2'b11) begin
        //     next_state <= IDLE;
        // end else begin
        //     state <= next_state;
        // end
    end
    

endmodule : cacheline_adapter