// Rotating-priority ("round-robin") bus arbiter.
//
// A priority pointer marks the highest-priority requester for the current
// cycle. Grant goes to the lowest-indexed asserting requester at or above
// the pointer; if none, it wraps and goes to the lowest-indexed requester
// overall. After a grant, the pointer advances to one past the granted
// index, so that requester becomes lowest-priority next time -- this is
// what guarantees every asserting requester is served within NUM_REQ
// arbitrations under saturation (nobody can be skipped twice before the
// pointer cycles all the way around back to them).
module rr_arbiter #(
    parameter int NUM_REQ = 4
) (
    input  logic                clk,
    input  logic                rst_n,
    input  logic [NUM_REQ-1:0]  req,
    output logic [NUM_REQ-1:0]  gnt
);

  localparam int PTR_WIDTH = (NUM_REQ <= 1) ? 1 : $clog2(NUM_REQ);

  function automatic logic [PTR_WIDTH-1:0] lsb_index(input logic [NUM_REQ-1:0] bits);
    lsb_index = '0;
    for (int i = NUM_REQ - 1; i >= 0; i--) begin
      if (bits[i]) lsb_index = PTR_WIDTH'(i);
    end
  endfunction

  logic [PTR_WIDTH-1:0] ptr;
  logic [NUM_REQ-1:0]   mask;
  logic [NUM_REQ-1:0]   masked_req;
  logic                 any_req;
  logic                 masked_any;
  logic [PTR_WIDTH-1:0] gnt_idx;
  logic [NUM_REQ-1:0]   gnt_comb;

  assign mask       = {NUM_REQ{1'b1}} << ptr;
  assign masked_req = req & mask;
  assign any_req     = |req;
  assign masked_any = |masked_req;

  always_comb gnt_idx = masked_any ? lsb_index(masked_req) : lsb_index(req);
  assign gnt_comb = any_req ? ({{(NUM_REQ - 1) {1'b0}}, 1'b1} << gnt_idx) : '0;

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      gnt <= '0;
      ptr <= '0;
    end else begin
      gnt <= gnt_comb;
      if (any_req)
        ptr <= (gnt_idx == PTR_WIDTH'(NUM_REQ - 1)) ? '0 : gnt_idx + PTR_WIDTH'(1);
    end
  end

endmodule
