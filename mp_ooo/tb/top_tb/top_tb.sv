    
    dram_if dram(.clk(clk), .rst(rst));
    mon_itf #(.CHANNELS(`RVFI_CHANNELS)) mon_itf(.clk(clk), .rst(rst));
    monitor #(.CHANNELS(`RVFI_CHANNELS)) monitor(.mon_itf(mon_itf));

    cpu dut(
        .clk            (clk),
        .rst            (rst),

        .dram_addr  (dram.addr  ),
        .dram_read  (dram.read  ),
        .dram_write (dram.write ),
        .dram_wdata (dram.wdata ),
        .dram_ready (dram.ready ),
        .dram_raddr (dram.raddr ),
        .dram_rdata (dram.rdata ),
        .dram_rvalid(dram.rvalid)
    );

    memory_model memory_model(
        .clk(clk),
        .dram_clk(dram_clk),
        .rst(rst),

        .dram_if(dram.dram)
    );

    always @(posedge clk) begin
        if (mon_itf.halt) begin
            $finish;
        end
        if (mon_itf.error != 0 || dram.error != 0) begin
            $fatal;
        end
    end

    `include `RVFI_REFERENCE_FILE

    initial begin
        rst         = '1;

        repeat (2) @(posedge clk);
        rst         = '0;
        repeat (2) @(posedge clk);

        // repeat (100) begin
        //     $display("INSTRUCTION FIFO STATUS - data_i: %08h, data_o: %08h, next_wr: %08h, next_re: %08h @ PC: %08h",
        //             dut.fetch.ififo.data_i,
        //             dut.fetch.ififo.data_o,
        //             dut.fetch.ififo.next_wr,
        //             dut.fetch.ififo.next_re,
        //             dut.fetch.pc);
        //     $display("FIFO DATA: %p", dut.fetch.ififo.queue);
        //     @(posedge clk);
        // end
    end


    // branch predictor statistics
    // int unsigned br_total;
    // int unsigned br_mispred;
    // int unsigned br_correct;

    // always_ff @(posedge clk) begin
    //     if (rst) begin
    //         br_total   <= 0;
    //         br_mispred <= 0;
    //         br_correct <= 0;
    //     end else if (dut.br_valid) begin
    //         br_total <= br_total + 1;
    //         if (dut.flush) begin
    //             br_mispred <= br_mispred + 1;
    //         end else begin
    //             br_correct <= br_correct + 1;
    //         end
    //     end
    // end

    // final begin
    //     $display("======== Branch Predictor Stats ========");
    //     $display("Total Branches : %0d", br_total);
    //     $display("Correct        : %0d", br_correct);
    //     $display("Mispredicted   : %0d", br_mispred);
    //     if (br_total > 0) begin
    //         $display("Accuracy       : %0.2f%%", (100.0 * real'(br_correct)) / real'(br_total));
    //     end else begin
    //         $display("Accuracy       : N/A");
    //     end
    //     $display("========================================");
    // end