    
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

    // shaman.... sacred geometry... 
    task simple_shaman_spell_evil(
    );
        repeat (10) begin
            $display("oiiioioioioiooioioioioooooioioiooo");
            repeat (1000000) @(posedge clk);
        end
    endtask : simple_shaman_spell_evil

    `include `RVFI_REFERENCE_FILE

    initial begin
        rst         = '1;

        repeat (2) @(posedge clk);
        rst         = '0;
        repeat (2) @(posedge clk);

        simple_shaman_spell_evil();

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
        $finish;
    end