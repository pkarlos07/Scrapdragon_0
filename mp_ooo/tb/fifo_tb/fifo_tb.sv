  parameter WIDTH = 8;
  parameter DEPTH = 16;
  parameter SEED = 1;
  parameter NUM_RANDOM = 2000;
  // ---------------------------------------------------------------------------
  // DUT signals
  // ---------------------------------------------------------------------------
  logic [WIDTH-1:0] data_i;
  logic [WIDTH-1:0] data_o;
  logic             push;
  logic             pop;
  logic             full;
  logic             empty;

  fifo #(
    .WIDTH(WIDTH),
    .DEPTH(DEPTH)
  ) dut (
    .clk   (clk),
    .rst   (rst),
    .data_i(data_i),
    .data_o(data_o),
    .push  (push),
    .pop   (pop),
    .full  (full),
    .empty (empty)
  );

  // ---------------------------------------------------------------------------
  // Reference model
  // Updated on posedge from the inputs driven at the previous negedge.
  // It never reads DUT outputs, so there is no race with the DUT.
  // ---------------------------------------------------------------------------
  logic [WIDTH-1:0] model_q[$];

  int errors      = 0;
  int push_cnt    = 0;
  int pop_cnt     = 0;
  int full_cycles = 0;
  int empty_cycles = 0;
  int cycle_no = 0;

  always @(posedge clk) begin
    bit m_full, m_empty, do_pop, do_push;
    if (rst) begin
      model_q.delete();
    end else begin
      m_full  = (model_q.size() == DEPTH);
      m_empty = (model_q.size() == 0);
      do_pop  = pop && !m_empty;
      do_push = push && (!m_full || pop);   // full: push needs a concurrent pop
      if (do_pop) begin
        void'(model_q.pop_front());
        pop_cnt++;
      end
      if (do_push) begin
        model_q.push_back(data_i);
        push_cnt++;
      end
    end
  end

  // Checker: runs at negedge, after the posedge update has settled, and before new inputs are driven.
  task automatic check_state();
    cycle_no++;
    if (empty !== (model_q.size() == 0)) begin
      errors++;
      $error("[%0t] cycle #%0d EMPTY mismatch: model=%0b dut=%0b count=%0d",
             $time, cycle_no, (model_q.size() == 0), empty, model_q.size());
    end
    if (full !== (model_q.size() == DEPTH)) begin
      errors++;
      $error("[%0t] cycle #%0d FULL mismatch: model=%0b dut=%0b count=%0d",
             $time, cycle_no, (model_q.size() == DEPTH), full, model_q.size());
    end
    if (model_q.size() > 0 && data_o !== model_q[0]) begin
      errors++;
      $error("[%0t] cycle #%0d DATA mismatch: expected head %h, got %h",
             $time, cycle_no, model_q[0], data_o);
    end
    if (model_q.size() == DEPTH) full_cycles++;
    if (model_q.size() == 0)     empty_cycles++;
  endtask

  // Driver: one clock cycle of stimulus
  task automatic cycle(input bit p, input bit q, input logic [WIDTH-1:0] d);
    @(negedge clk);
    push    = p;
    data_i  = d;
    // Avoid the unspecified case of a concurrent push+pop into an empty FIFO
    pop     = (model_q.size() == 0 && p) ? 1'b0 : q;
    @(posedge clk);
    check_state();
  endtask

  task automatic apply_reset();
    rst = 1;
    cycle(0, 0, '0);
    cycle(0, 0, '0);
    rst = 0;
  endtask

  // ---------------------------------------------------------------------------
  // Directed tests
  // ---------------------------------------------------------------------------
  task automatic test_basic();
    $display("[TEST] basic push/pop");
    for (int i = 0; i < 4; i++) cycle(1, 0, WIDTH'(i + 1));
    for (int i = 0; i < 4; i++) cycle(0, 1, '0);
  endtask

  task automatic test_fill_drain();
    $display("[TEST] fill to full, reject push, concurrent push/pop, drain");
    for (int i = 0; i < DEPTH; i++) cycle(1, 0, WIDTH'(i));
    // Push while full with no concurrent pop: must be ignored
    cycle(1, 0, '1);
    // Push while full with concurrent pop: pop and push both take effect
    cycle(1, 1, WIDTH'(8'hA5));
    // Drain completely
    while (model_q.size() > 0) cycle(0, 1, '0);
    // Pop while empty with no concurrent push: must be ignored
    cycle(0, 1, '0);
    cycle(0, 1, '0);
  endtask

  task automatic test_random(input integer NUM_RANDOM);
    int   wpct;
    bit   p, q;
    $display("[TEST] random traffic, %0d cycles", NUM_RANDOM);
    for (int i = 0; i < NUM_RANDOM; i++) begin
      // Rotate write bias to exercise mostly-empty, balanced, and mostly-full
      case ((i / 500) % 3)
        0: wpct = 30;
        1: wpct = 50;
        default: wpct = 80;
      endcase
      p = ($urandom % 100) < wpct;
      q = ($urandom % 100) < 50;
      cycle(p, q, $urandom);
    end
    while (model_q.size() > 0) cycle(0, 1, '0);
  endtask

  // ---------------------------------------------------------------------------
  // Main sequence
  // ---------------------------------------------------------------------------
  initial begin
    $display("fifo testbench: WIDTH=%0d DEPTH=%0d", WIDTH, DEPTH);
    $srandom(SEED);
    push = 0; pop = 0; data_i = '0; rst = 1;

    apply_reset();
    test_basic();
    apply_reset();
    test_fill_drain();
    apply_reset();
    test_random(NUM_RANDOM);

    cycle(0, 0, '0);   // final check of the last transaction

    $display("---------------------------------------------");
    $display("Pushes accepted : %0d", push_cnt);
    $display("Pops accepted   : %0d", pop_cnt);
    $display("Cycles full     : %0d", full_cycles);
    $display("Cycles empty    : %0d", empty_cycles);
    $display("Errors          : %0d", errors);
    if (errors == 0) $display("*** TEST PASSED ***");
    else             $display("*** TEST FAILED ***");
    $display("---------------------------------------------");
    $finish;
  end

  // Watchdog
  initial begin
    #(10_000_000_000_000);
    $error("Watchdog timeout");
    $finish;
  end

  always @(posedge clk) begin
    /*$display("[%0t] cycle #%0d push: %d pop: %d data_i: %h data_o %h next_wr: %h next_re: %h empty: %d full: %d",
              $time, cycle_no, dut.push, dut.pop, dut.data_i, dut.data_o, dut.next_wr, dut.next_re, dut.empty, dut.full);*/
  end

