module dcache 
import rv32im_types::*;
#(
    parameter NUM_WAYS      = 4,
    parameter WAY_BITS      = $clog2(NUM_WAYS)
)
(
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
    // input registers
    logic   [3:0]       rmask;
    logic   [3:0]       wmask;
    logic   [31:0]      addr;

    // address shortcuts
    logic   [4:0]       off;
    logic   [3:0]       set;
    logic   [22:0]      tag;
    assign off = addr[4:0];
    assign set = addr[8:5];
    assign tag = addr[31:9];

    logic               pending_request;
    logic               accept_request;

    // per-way outputs
    logic   [255:0]     data_out    [NUM_WAYS];
    logic   [22:0]      tag_out     [NUM_WAYS];
    logic               valid_out   [NUM_WAYS];

    // per-way inputs
    logic   [255:0]     data_din;
    logic   [22:0]      tag_din;
    logic               valid_din;

    // selection signals
    logic   [(NUM_WAYS-1):0]    data_csb, tag_csb, valid_csb;
    logic   [(NUM_WAYS-1):0]    data_web, tag_web, valid_web;

    // plru inputs
    logic   [(WAY_BITS-1):0]    plru_input_way;
    logic                       update_plru;

    // hit/eviction ways
    logic                       hit;
    logic   [(WAY_BITS-1):0]    hit_way;
    logic   [(WAY_BITS-1):0]    victim_way;
    logic   [(WAY_BITS-1):0]    victim_way_reg;

    logic   [255:0]     data_buf;
    logic   [1:0]       beat;

    assign accept_request = !rst && !pending_request && (!(|rmask) || !(|wmask) || hit);

    logic   [3:0]      set_reg;
    assign set_reg = (accept_request) ? ufp_addr[8:5] : set;

    // cache data
    // generate NUM_WAYS ways (each with length of num sets)
    generate for (genvar i = 0; i < NUM_WAYS; i++) begin : arrays
        // cache data
        mp_cache_data_array data_array (
            .clk0       (clk),
            .csb0       (data_csb[i]),
            .web0       (data_web[i]),
            .wmask0     ('1),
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
        .set            (set),
        .plru_input_way (plru_input_way),
        .plru_evict_way (victim_way)
    );

    always_comb begin
        // defaults
        ufp_rdata   = '0;
        ufp_resp    = '0;

        dram_addr   = 'x;
        dram_read   = '0;
        dram_write  = '0;
        dram_wdata  = '0;

        data_csb    = '0;
        tag_csb     = '0;
        valid_csb   = '0;

        data_web    = '1;
        tag_web     = '1;
        valid_web   = '1;

        data_din    = '0;
        tag_din     = '0;
        valid_din   = '0;

        update_plru = '0;
        plru_input_way = hit_way;

        if (!rst && !pending_request && (|rmask || |wamsk)) begin
            if (hit) begin // Stage 1: Hit or Request
                // hit so combinationally assign output
                ufp_resp        = '1;
                update_plru     = '1;
            end else if (dram_ready) begin // Stage 2: Receive data from dram, set into cache
                // clean miss, send memory request
                dram_addr       = {addr[31:5], 5'b0};
                dram_read       = '1;
            end
        end

        ufp_rdata   = data_out[hit_way][addr[4:2]*32 +: 32];
        
        if (!rst && beat == 2'd3 && pending_request && dram_rvalid && dram_raddr == {addr[31:5], 5'b0}) begin
            data_din                    = {dram_rdata, data_buf[191:0]};
            data_web[victim_way_reg]    = '0;
            
            tag_din                     = addr[31:9];
            tag_web[victim_way_reg]     = '0;

            valid_din                   = '1;
            valid_web[victim_way_reg]   = '0;

            ufp_resp                    = '1;
            ufp_rdata                   = data_din[addr[4:2]*32 +: 32];

            update_plru                 = '1;
            plru_input_way              = victim_way_reg;
        end
    end


    // hit detection and eviction decision
    // check all four sets, store hit set
    // also determine if any empty spots to evict
    always_comb begin
        hit         = '0;
        hit_way     = '0;
        for (integer unsigned i = 0; i < NUM_WAYS; i++) begin
            if (valid_out[i] && (tag_out[i] == tag)) begin
                hit_way = WAY_BITS'(i);
                hit     = '1;
            end
        end
    end


    always_ff @(posedge clk) begin
        if (rst) begin
            pending_request         <= '0;
            addr                    <= '0;
            rmask                   <= '0;
            beat                    <= '0;
            data_buf                <= '0;
            victim_way_reg          <= '0;
        end else begin
            if (accept_request) begin  // hit
                addr                <= ufp_addr;
                rmask               <= ufp_rmask;
            end
            
            if (dram_read && dram_ready) begin
                pending_request     <= '1;
                victim_way_reg      <= victim_way;
                beat                <= '0;
                data_buf            <= '0;
            end else if (pending_request && dram_rvalid && dram_raddr == {addr[31:5], 5'b0}) begin // increment clean miss
                data_buf[beat*64 +: 64] <= dram_rdata;
                if (beat == 2'd3) begin
                    pending_request <= '0;
                    beat            <= '0;
                    rmask           <= '0;
                end else
                    beat            <= beat + 2'd1;
            end
        end
    end

endmodule : dcache