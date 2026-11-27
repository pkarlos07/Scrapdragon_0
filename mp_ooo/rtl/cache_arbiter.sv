module cache_arbiter 
import rv32im_types::*;
(
    input   logic               clk,
    input   logic               rst,

    // instruction cache signals
    input   logic   [31:0]      icache_addr,
    input   logic               icache_read,
    output  logic   [255:0]     icache_rdata,
    output  logic               icache_rvalid,
    output  logic               icache_ready,

    // data cache signals
    input   logic   [31:0]      dcache_addr,
    input   logic               dcache_read,
    input   logic               dcache_write,
    input   logic   [255:0]     dcache_wdata,
    output  logic   [255:0]     dcache_rdata,
    output  logic               dcache_rvalid,
    output  logic               dcache_ready,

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

    // pending requests signals
    logic               pending_icache_req;
    logic               pending_dcache_req;

    // pending request details
    logic   [31:0]      pending_icache_addr;
    logic               pending_icache_read;

    logic   [31:0]      pending_dcache_addr;
    logic   [255:0]     pending_dcache_wdata;
    logic               pending_dcache_read;
    logic               pending_dcache_write;

    // currently serving request signals
    logic               serving_dcache;
    logic               serving_icache;

    // memory request details
    logic   [31:0]      burst_addr;
    logic   [255:0]     burst_data_buf;
    logic   [255:0]     burst_wdata;
    logic               burst_read;
    logic               burst_write;

    logic   [1:0]       burst_beat;
    logic               burst_active;
    logic               burst_is_dcache;
    
    assign icache_ready = !rst && !pending_icache_req;
    assign dcache_ready = !rst && !pending_dcache_req;

    always_comb begin
        serving_dcache  = '0;
        serving_icache  = '0;
        dram_addr       = '0;
        dram_read       = '0;
        dram_write      = '0;
        dram_wdata      = '0;
        if (!rst && dram_ready && !burst_active) begin
            // serve requests
            // serve pending before not pending, then dcache before icache
            if (pending_dcache_req) begin
                dram_addr       = pending_dcache_addr;
                dram_read       = pending_dcache_read;
                dram_write      = pending_dcache_write;
                dram_wdata      = pending_dcache_wdata[63:0];
                serving_dcache  = '1;
            end else if (pending_icache_req) begin
                dram_addr       = pending_icache_addr;
                dram_read       = pending_icache_read;
                serving_icache  = '1;
            end else if (dcache_read || dcache_write) begin
                dram_addr       = dcache_addr;
                dram_read       = dcache_read;
                dram_write      = dcache_write;
                dram_wdata      = dcache_wdata[63:0];
                serving_dcache  = '1;
            end else if (icache_read) begin
                dram_addr       = icache_addr;
                dram_read       = icache_read;
                serving_icache  = '1;
            end
        end else if (!rst && burst_active && burst_write) begin
            // logic for ongoing writes (need to hold dram_write high and set wdata)
            dram_addr       = burst_addr;
            dram_write      = burst_write;
            dram_wdata      = burst_wdata[burst_beat*64 +: 64];
        end
    end
    
    // create and handle pending requests
    always_ff @(posedge clk) begin
        if (rst) begin
            pending_icache_req      <= '0;
            pending_icache_addr     <= '0;
            pending_icache_read     <= '0;

            pending_dcache_req      <= '0;
            pending_dcache_addr     <= '0;
            pending_dcache_wdata    <= '0;
            pending_dcache_read     <= '0;
            pending_dcache_write    <= '0;
        end else begin
            // clear pending requests if currently serving them
            if (serving_icache) begin
                pending_icache_req          <= '0;
            end
            if (serving_dcache) begin
                pending_dcache_req          <= '0;
            end

            // create pending requests if not currently serving them
            if (icache_ready && icache_read && !serving_icache) begin
                pending_icache_req      <= '1;
                pending_icache_addr     <= icache_addr;
                pending_icache_read     <= icache_read;
            end
            if (dcache_ready && (dcache_read || dcache_write) && !serving_dcache) begin
                pending_dcache_req      <= '1;
                pending_dcache_addr     <= dcache_addr;
                pending_dcache_read     <= dcache_read;
                pending_dcache_write    <= dcache_write;
                pending_dcache_wdata    <= dcache_wdata;
            end
        end
    end

    // handle pending request
    always_ff @(posedge clk) begin
        if (rst) begin
            burst_addr              <= '0;
            burst_data_buf          <= '0;
            burst_wdata             <= '0;
            burst_read              <= '0;
            burst_write             <= '0;

            burst_beat              <= '0;
            burst_active            <= '0;
            burst_is_dcache         <= '0;

            icache_rdata            <= '0;
            icache_rvalid           <= '0;
            dcache_rdata            <= '0;
            dcache_rvalid           <= '0;
        end else begin
            icache_rvalid           <= '0;
            dcache_rvalid           <= '0;

            // start a new burst
            if ((dram_read || dram_write) && dram_ready && !burst_active) begin
                burst_active        <= '1;
                burst_addr          <= dram_addr;
                burst_read          <= dram_read;
                burst_write         <= dram_write;
                burst_is_dcache     <= serving_dcache;
                burst_data_buf      <= '0;
                burst_beat          <= '0;

                if (dram_write) begin
                    burst_beat          <= 2'd1; // since first write already accepted
                    burst_wdata         <= (pending_dcache_req) ? pending_dcache_wdata : dcache_wdata; // determine which wdata to use
                end else begin
                    burst_beat          <= '0;
                end
            end
            // handle read burst
            else if (burst_active && burst_read && dram_rvalid && dram_raddr == {burst_addr[31:5], 5'b0}) begin
                burst_data_buf[burst_beat*64 +: 64] <= dram_rdata;
                if (burst_beat == 2'd3) begin
                    burst_beat      <= '0;
                    burst_active    <= '0;
                    burst_read      <= '0;
                    if (burst_is_dcache) begin
                        dcache_rdata    <= {dram_rdata, burst_data_buf[191:0]};
                        dcache_rvalid   <= '1;
                    end else begin
                        icache_rdata    <= {dram_rdata, burst_data_buf[191:0]};
                        icache_rvalid   <= '1;
                    end
                end else begin
                    burst_beat      <= burst_beat + 2'd1;
                end
            end
            // handle write burst
            else if (burst_active && burst_write && dram_ready) begin
                if (burst_beat == 2'd3) begin
                    burst_beat      <= '0;
                    burst_active    <= '0;
                    burst_write     <= '0;
                    dcache_rvalid   <= '1;
                end else begin
                    burst_beat      <= burst_beat + 2'd1;
                end
            end
        end
    end

endmodule : cache_arbiter