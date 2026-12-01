    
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

    int unsigned idle_cycles = 0;

always @(posedge clk) begin
    if (rst || dut.rob_commit != 0) begin
        idle_cycles = 0;
    end else begin
        idle_cycles++;
        if (idle_cycles == 1000) begin
            $display("STALL order=%0d ROB head=%0d tail=%0d empty=%b done=%b flush=%b",
                     dut.order_base, dut.rob.head_ptr, dut.rob.tail_ptr,
                     dut.rob_empty, dut.cm_rob_entry[0].done, dut.flush);

            $display("HEAD type=%0d lsq_idx=%0d | LSQ head=%0d tail=%0d rob=%0d ready=%b committed=%b rm=%b wm=%b",
                     dut.cm_rob_entry[0].i_type, dut.cm_rob_entry[0].lsq_idx,
                     dut.lsq.head_ptr, dut.lsq.tail_ptr, dut.lsq.lsq_inst.rob_addr,
                     dut.lsq.lsq_inst.ready, dut.lsq.lsq_inst.committed,
                     dut.lsq.lsq_inst.rmask, dut.lsq.lsq_inst.wmask);

            $display("DC addr=%h rm=%b wm=%b resp=%b | load_wb=%b",
                     dut.dcache_addr, dut.dcache_rmask, dut.dcache_wmask,
                     dut.dcache_resp, dut.wb_lsq_valid);
        end
    end
end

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