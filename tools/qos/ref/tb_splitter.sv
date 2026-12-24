`timescale 1ns/1ps
`include "axi/typedef.svh"

module tb_splitter;
  typedef logic [31:0] addr_t;
  typedef logic [31:0] data_t;
  typedef logic [3:0] strb_t;
  typedef logic [1:0] id_t;
  typedef logic [0:0] user_t;
  `AXI_TYPEDEF_ALL(axi, addr_t, id_t, data_t, strb_t, user_t)

  logic clk = 0, rst_n = 0;
  logic [7:0] len_limit;
  axi_req_t up, dn;
  axi_resp_t ur, dr;
  always #5 clk = ~clk;

  axi_gran_burst_splitter #(
    .MaxReadTxns(4), .MaxWriteTxns(4), .CutPath(0), .DisableChecks(0),
    .AddrWidth(32), .DataWidth(32), .IdWidth(2), .UserWidth(1),
    .axi_req_t(axi_req_t), .axi_resp_t(axi_resp_t),
    .axi_aw_chan_t(axi_aw_chan_t), .axi_w_chan_t(axi_w_chan_t),
    .axi_b_chan_t(axi_b_chan_t), .axi_ar_chan_t(axi_ar_chan_t),
    .axi_r_chan_t(axi_r_chan_t)
  ) dut (
    .clk_i(clk), .rst_ni(rst_n), .len_limit_i(len_limit),
    .slv_req_i(up), .slv_resp_o(ur), .mst_req_o(dn), .mst_resp_i(dr)
  );

  // Scalar aliases keep packed AXI fields easy to inspect in GTKWave.
  wire up_ar_fire = up.ar_valid && ur.ar_ready;
  wire dn_ar_fire = dn.ar_valid && dr.ar_ready;
  wire dn_r_fire = dn.r_ready && dr.r_valid;
  wire up_r_fire = up.r_ready && ur.r_valid;
  wire [31:0] dn_addr = dn.ar.addr;
  wire [7:0] dn_len = dn.ar.len;
  wire dn_last = dr.r.last;
  wire up_last = ur.r.last;
  wire [31:0] up_data = ur.r.data;

  // One original request at a time. The memory accepts one fragment at a time.
  task automatic run_read(input int n, input int cap);
    int issued, sent, got, left, size, fragments, lasts, requests;
    issued=0; sent=0; got=0; left=0; fragments=0; lasts=0; requests=0;
    @(negedge clk);
    len_limit = 8'(cap-1);
    up = '0;
    up.ar.addr = 'h1000;
    up.ar.id = 1;
    up.ar.len = 8'(n-1);
    up.ar.size = 2;
    up.ar.burst = axi_pkg::BURST_INCR;
    up.ar.cache = 4'b0010;
    up.ar_valid = 1;
    up.r_ready = 1;
    while (got < n || requests == 0 || sent < n) begin
      dr = '0;
      dr.ar_ready = (left == 0);
      dr.r_valid = (left > 0);
      dr.r.id = 1;
      dr.r.data = 32'habc00000 + sent;
      dr.r.last = (left == 1);
      @(posedge clk);
      if (up_ar_fire) requests++;
      if (dn_ar_fire) begin
        size = (n-issued < cap) ? n-issued : cap;
        if (size <= 0 || dn_addr !== 32'h1000 + 4*issued ||
            dn_len !== 8'(size-1) || dn.ar.id !== 2'd1 ||
            dn.ar.size !== 3'd2 || dn.ar.burst !== axi_pkg::BURST_INCR)
          $fatal(1, "Bad fragment %0d addr=%h len=%0d", fragments, dn_addr, dn_len);
        $display("  AR addr=%h beats=%0d", dn_addr, size);
        fragments++; issued += size; left = size;
      end
      if (dn_r_fire) begin
        sent++; left--;
      end
      if (up_r_fire) begin
        if (got >= sent || ur.r.id !== 2'd1 || ur.r.resp !== 2'b00 ||
            up_data !== 32'habc00000 + got || up_last !== (got == n-1))
          $fatal(1, "Bad response at beat %0d data=%h last=%b", got, up_data, up_last);
        if (up_last) lasts++;
        got++;
      end
      @(negedge clk);
      if (requests != 0) up.ar_valid = 0;
    end
    dr = '0;
    dr.ar_ready = 1;
    repeat (4) begin
      @(posedge clk);
      if (dn_ar_fire || up_r_fire) $fatal(1, "Extra transfer after completion");
    end
    if (requests != 1 || issued != n || got != n || sent != n || left != 0 ||
        fragments != (n+cap-1)/cap || lasts != 1) $fatal(1, "Count mismatch");
    $display("PASS beats=%0d cap=%0d fragments=%0d upstream_last=%0d", n, cap, fragments, lasts);
  endtask

  initial begin
    $dumpfile("splitter.vcd");
    $dumpvars(0, tb_splitter);
    up='0; dr='0; len_limit=3;
    repeat (4) @(negedge clk);
    rst_n=1;
    run_read(4,4);
    run_read(16,4);
    run_read(10,4);
    run_read(16,1);
    $display("PASS 4/4 directed read cases");
    $finish;
  end
  initial #50000 $fatal(1, "Read timeout");
endmodule
