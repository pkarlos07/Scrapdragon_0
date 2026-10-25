    
    //---------------------------------------------------------------------------------
    // TODO: Declare cache port signals:
    //---------------------------------------------------------------------------------
    
    dram_if dram(.clk(clk), .rst(rst));
    memory_model memory_model(
        .clk(clk),
        .dram_clk(dram_clk),
        .rst(rst),

        .dram_if(dram.dram)
    );

    // mon_itf #(.CHANNELS(`RVFI_CHANNELS)) mon_itf(.clk(clk), .rst(rst));
    // monitor #(.CHANNELS(`RVFI_CHANNELS)) monitor(.mon_itf(mon_itf));

    logic [31:0]  ufp_addr;
    logic [3:0]   ufp_rmask;
    logic [3:0]   ufp_wmask;
    logic [31:0]  ufp_rdata;
    logic [31:0]  ufp_wdata;
    logic         ufp_resp;

    //---------------------------------------------------------------------------------
    // TODO: Instantiate the DUT 
    //---------------------------------------------------------------------------------
    icache dut (
        .clk       (clk),
        .rst       (rst),

        .ufp_addr  (ufp_addr),
        .ufp_rmask (ufp_rmask),
        // .ufp_wmask (ufp_wmask),
        .ufp_rdata (ufp_rdata),
        // .ufp_wdata (ufp_wdata),
        .ufp_resp  (ufp_resp),

        .dram_addr  (dram.addr  ),
        .dram_read  (dram.read  ),
        // .dram_write (dram.write ),
        // .dram_wdata (dram.wdata ),
        .dram_ready (dram.ready ),
        .dram_raddr (dram.raddr ),
        .dram_rdata (dram.rdata ),
        .dram_rvalid(dram.rvalid)
    );

    //---------------------------------------------------------------------------------
    // TODO: Write tasks to test various functionalities:
    //---------------------------------------------------------------------------------
    covergroup cg @(posedge clk);
        // all_fsm_states           : coverpoint dut.curr_state iff (!rst);
        // writeback_to_pmem        : coverpoint dut.dram_write {bins assert_write = {1};}
        all_sets                 : coverpoint ufp_addr[8:5] iff (ufp_rmask != '0 || ufp_wmask != '0);
        // read_all_cachelines_way0 : coverpoint dut.datapath.way0.addr iff (dut.ufp_rmask != '0);
    endgroup : cg

    // simple cache read
    task read(
        input   logic   [31:0]  addr,
        input   logic   [3:0]   mask,
        output  logic   [31:0]  data
    );
        ufp_addr    <= addr;
        ufp_rmask   <= mask;
        ufp_wmask   <= '0;

        while (!ufp_resp) @(posedge clk);
        data = ufp_rdata;

        ufp_rmask   <= '0;
        // @(posedge clk);
    endtask : read

    // simple cache write
    task write(
        input   logic   [31:0]  addr,
        input   logic   [3:0]   mask,
        input   logic   [31:0]  data
    );
        ufp_addr    <= addr;
        ufp_wdata   <= data;
        ufp_wmask   <= mask;
        ufp_rmask   <= '0;

        while (!ufp_resp) @(posedge clk);

        ufp_wmask   <= '0;
        @(posedge clk);
    endtask : write

    // simple dram write
    task dram_write(
        input   logic   [31:0]  addr,
        input   logic   [63:0]  data
    );
        dram.addr   <= addr;
        dram.wdata  <= data;
        dram.read   <= '0;
        dram.write  <= '1;

        while (!dram.ready) @(posedge clk);

        dram.write   <= '0;
        @(posedge clk);
    endtask : dram_write

    // check data function
    function void check_data(
        logic   [31:0]  actual,
        logic   [31:0]  expected,
        logic   [31:0]  addr
    );
        if (actual !== expected) begin
            $error("Fail at address 0x%08h: Expected 0x%08h, got 0x%08h", 
                   addr, expected, actual);
            $fatal;
        end
    endfunction : check_data

    //---------------------------------------------------------------------------------
    // TODO: Main initial block that calls your tasks, then calls $finish
    //---------------------------------------------------------------------------------
    
    initial begin
        logic   [31:0]  wdata;
        logic   [31:0]  rdata;
        logic   [31:0]  addr;
        logic           writing;

        $display("Initializing... ");
        rst         = '1;
        ufp_addr    = '0;
        ufp_rmask   = '0;
        ufp_wmask   = '0;
        ufp_wdata   = '0;

        repeat (2) @(posedge clk);
        rst         = '0;
        repeat (2) @(posedge clk);
        $display("Complete\n");



        // $display("Running Random Tests...");

        // for (integer i = 0; i < 1000; i++) begin
        //     // restrict to same set, 5 different tags, no offset
        //     std::randomize(addr, wdata, writing) with {
        //         addr[8:5]  == 4'd15;
        //         addr[4:0]  == '0;
        //         addr[31:9] inside {23'd1, 23'd2, 23'd3, 23'd4, 23'd5};
        //     };
        //     @(posedge clk);
        //     if (writing)
        //         write(addr, 4'b1111, wdata);
        //     else
        //         read(addr, 4'b1111, rdata);
        // end



        // // timing tests
        $display("Running Timing Tests...");
        
        // dram_write(32'h00000040, 32'h1234ABCD); // cold write
        // dram_write(32'h00000040, 4'b1111, 32'h0F0F0F0F); // write hit
        read(32'h00000060, 4'b1111, rdata); // cold read
        read(32'h00000060, 4'b1111, rdata); // read hit
        @(posedge clk)

        // // setup dirty
        // write(32'h00000080, 4'b1111, 32'hD0D0D0D0); // Way 0 dirty
        // write(32'h00000280, 4'b1111, 32'hD1D1D1D1); // Way 1 dirty
        // write(32'h00000480, 4'b1111, 32'hD2D2D2D2); // Way 2 dirty
        // write(32'h00000680, 4'b1111, 32'hD3D3D3D3); // Way 3 dirty
        // read(32'h00000880, 4'b1111, rdata);

        $display("Timing Tests Complete\n");



        // $display("Running Simple Tests...");

        // simple write/read
        // dram_write('0, 32'h01020304);
        // read('0, 4'b1111, rdata);
        // check_data(rdata, 32'h01020304, '0);

        // // write many (fill cache), read
        // for (integer i = 0; i < 20; i++) begin
        //     write(32'(i * 4), 4'b1111, 32'(i * 4));
        // end
        // read(32'd40, 4'b1111, rdata);
        // check_data(rdata, 32'd40, 32'd40);

        // // partial write
        // write(32'h00001000, 4'b1111, 32'hFFFFFFFF);
        // write(32'h00001000, 4'b0001, 32'h000000AA); 
        // read(32'h00001000, 4'b1111, rdata);
        // check_data(rdata, 32'hFFFFFFAA, 32'h00001000);

        // // plru
        // // write to all 4 ways, write to 0th set (should evict way 0 and writeback)
        // write(32'h00000000, 4'b1111, 32'hDDDD0000);
        // write(32'h00000200, 4'b1111, 32'hDDDD0001);
        // write(32'h00000400, 4'b1111, 32'hDDDD0002);
        // write(32'h00000600, 4'b1111, 32'hDDDD0003);
        // write(32'h00000800, 4'b1111, 32'hDDDD0004);
        // read(32'h00000000, 4'b1111, rdata);
        // check_data(rdata, 32'hDDDD0000, 32'h00000000);
        // read(32'h00000800, 4'b1111, rdata);
        // check_data(rdata, 32'hDDDD0004, 32'h00000800);

        // $display("Simple Tests Complete\n");

        

        $display("All Testcases Passed\n");
        $finish;
    end

