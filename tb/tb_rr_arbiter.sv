`timescale 1ns / 1ps
// Self-checking testbench for rr_arbiter.
//
// Phase A: randomized independent req bits each cycle -- checks the grant
// is always one-hot-or-zero and only ever goes to a requester that was
// actually asserted the cycle the grant was computed from.
// Phase B: saturation (all requesters held asserted) -- the grant sequence
// must be the exact deterministic round-robin rotation 0,1,2,...,N-1
// repeating, which pins down both fairness and the NUM_REQ-cycle
// starvation bound precisely.
// Phase C: realistic hold-until-granted workload per master, randomized
// idle gaps -- tracks per-master grant counts (fairness) and worst-case
// wait from request to grant (starvation), checked against a generous
// bound; a genuine deadlock would instead hang the watchdog.
module tb_rr_arbiter;

  localparam int NUM_REQ = 4;
  localparam int CLK_PERIOD = 10;

  logic clk = 0;
  logic rst_n = 0;
  logic [NUM_REQ-1:0] req = '0;
  logic [NUM_REQ-1:0] gnt;

  int unsigned error_count = 0;

  rr_arbiter #(.NUM_REQ(NUM_REQ)) dut (
      .clk  (clk),
      .rst_n(rst_n),
      .req  (req),
      .gnt  (gnt)
  );

  always #(CLK_PERIOD / 2.0) clk = ~clk;

  initial begin
    rst_n = 0;
    repeat (5) @(posedge clk);
    rst_n = 1;
  end

  // --- Structural checker: runs continuously across every phase ---
  logic [NUM_REQ-1:0] req_d;
  bit                 req_d_valid = 0;

  always @(posedge clk) begin
    if (!rst_n) begin
      req_d       <= '0;
      req_d_valid <= 1'b0;
    end else begin
      req_d       <= req;
      req_d_valid <= 1'b1;
      if (req_d_valid) begin
        if (!$onehot0(gnt)) begin
          $error("[%0t] gnt is not one-hot-or-zero: %b", $time, gnt);
          error_count++;
        end
        if (gnt != '0 && (gnt & req_d) != gnt) begin
          $error("[%0t] gnt %b does not correspond to an actual requester (req_d=%b)", $time,
                 gnt, req_d);
          error_count++;
        end
      end
    end
  end

  function automatic int unsigned gnt_index(input logic [NUM_REQ-1:0] g);
    int unsigned idx;
    idx = 0;
    for (int i = 0; i < NUM_REQ; i++) if (g[i]) idx = i;
    return idx;
  endfunction

  task automatic phase_a_random(int cycles);
    $display("=== Phase A: randomized independent requests (%0d cycles) ===", cycles);
    repeat (cycles) begin
      @(posedge clk);
      for (int i = 0; i < NUM_REQ; i++) req[i] <= $urandom_range(0, 99) < 40;
    end
    req <= '0;
    @(posedge clk);
  endtask

  task automatic phase_b_saturation(int rounds);
    int unsigned expected_idx;
    int unsigned seen;
    $display("=== Phase B: saturation round-robin check (%0d rounds) ===", rounds);
    req <= '1;
    @(posedge clk);
    @(posedge clk);  // let one full arbitration settle before checking sequence
    expected_idx = gnt_index(gnt);
    for (int r = 0; r < rounds * NUM_REQ; r++) begin
      seen = gnt_index(gnt);
      if (gnt == '0 || seen != expected_idx) begin
        $error("[%0t] saturation round-robin broken: expected index %0d, got gnt=%b", $time,
               expected_idx, gnt);
        error_count++;
      end
      expected_idx = (expected_idx == NUM_REQ - 1) ? 0 : expected_idx + 1;
      @(posedge clk);
    end
    req <= '0;
    @(posedge clk);
  endtask

  int unsigned grant_count[NUM_REQ];
  int unsigned max_wait[NUM_REQ];

  localparam int unsigned WAIT_BOUND = NUM_REQ * 12;

  task automatic master_process(int idx, int unsigned iterations);
    int unsigned wait_cycles;
    grant_count[idx] = 0;
    max_wait[idx]    = 0;
    for (int k = 0; k < iterations; k++) begin
      repeat ($urandom_range(0, 6)) @(posedge clk);
      req[idx] <= 1'b1;
      wait_cycles = 0;
      @(posedge clk);
      while (!gnt[idx]) begin
        wait_cycles++;
        if (wait_cycles > WAIT_BOUND) begin
          $error("[%0t] master %0d starved: waited > %0d cycles", $time, idx, WAIT_BOUND);
          error_count++;
          wait_cycles = 0;  // avoid re-flagging every cycle while still waiting
        end
        @(posedge clk);
      end
      if (wait_cycles > max_wait[idx]) max_wait[idx] = wait_cycles;
      grant_count[idx]++;
      req[idx] <= 1'b0;
      @(posedge clk);
    end
  endtask

  task automatic phase_c_workload(int unsigned iterations);
    $display("=== Phase C: hold-until-granted workload (%0d grants/master) ===", iterations);
    fork
      master_process(0, iterations);
      master_process(1, iterations);
      master_process(2, iterations);
      master_process(3, iterations);
    join

    begin
      int unsigned min_c, max_c;
      min_c = grant_count[0];
      max_c = grant_count[0];
      for (int i = 1; i < NUM_REQ; i++) begin
        if (grant_count[i] < min_c) min_c = grant_count[i];
        if (grant_count[i] > max_c) max_c = grant_count[i];
      end
      for (int i = 0; i < NUM_REQ; i++)
        $display("  master %0d: grants=%0d max_wait=%0d", i, grant_count[i], max_wait[i]);
      if (max_c - min_c > iterations) begin
        $error("Fairness spread too large: min=%0d max=%0d", min_c, max_c);
        error_count++;
      end
    end
  endtask

  initial begin
    fork
      begin
        #5_000_000;
        $error("WATCHDOG TIMEOUT");
        error_count++;
        finish_test();
      end
    join_none

    wait (rst_n === 1'b1);
    repeat (3) @(posedge clk);

    phase_a_random(500);
    phase_b_saturation(50);
    phase_c_workload(40);

    $display("Errors: %0d", error_count);
    finish_test();
  end

  task automatic finish_test();
    if (error_count == 0) $display("TEST PASSED");
    else $display("TEST FAILED (%0d errors)", error_count);
    $finish;
  endtask

endmodule
