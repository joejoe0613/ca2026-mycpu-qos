`timescale 1ns/1ps
`include "axi/typedef.svh"

module tb_splitter_write;
  typedef logic [31:0] addr_t;
  typedef logic [31:0] data_t;
  typedef logic [3:0] strb_t;
  typedef logic [1:0] id_t;
  typedef logic [0:0] user_t;
  `AXI_TYPEDEF_ALL(axi, addr_t, id_t, data_t, strb_t, user_t)

  logic clk = 0, rst_n = 0;
  logic [7:0] len_limit;
  logic [3:0] case_id;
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

  wire up_aw_fire = up.aw_valid && ur.aw_ready;
  wire dn_aw_fire = dn.aw_valid && dr.aw_ready;
  wire up_w_fire = up.w_valid && ur.w_ready;
  wire dn_w_fire = dn.w_valid && dr.w_ready;
  wire up_b_fire = up.b_ready && ur.b_valid;
  wire dn_b_fire = dn.b_ready && dr.b_valid;
  wire [31:0] dn_addr = dn.aw.addr;
  wire [7:0] dn_len = dn.aw.len;
  wire [31:0] dn_data = dn.w.data;
  wire up_last = up.w.last;
  wire dn_last = dn.w.last;
  wire [1:0] up_bresp = ur.b.resp;

  // One upstream burst. The sink accepts AW and W independently.
  // Every completed fragment queues one OKAY response for the next cycle.
  task automatic run_write(input int idx, input int n, input int cap);
    int aws, assigned_beats, fragments, sent, got, ends, replies, completions;
    int expected, size;
    bit boundary;
    aws=0; assigned_beats=0; fragments=0; sent=0; got=0;
    ends=0; replies=0; completions=0; expected=(n+cap-1)/cap;
    @(negedge clk);
    case_id=4'(idx);
    len_limit=8'(cap-1);
    up='0; dr='0;
    up.aw.addr=32'h1000; up.aw.id=1; up.aw.len=8'(n-1);
    up.aw.size=2; up.aw.burst=axi_pkg::BURST_INCR; up.aw.cache=4'b0010;
    up.b_ready=1;
    dr.aw_ready=1; dr.w_ready=1; dr.b.id=1; dr.b.resp=axi_pkg::RESP_OKAY;
    while (completions == 0) begin
      up.aw_valid=(aws==0);
      up.w_valid=(aws==1 && sent<n);
      up.w.data=32'habc00000+sent;
      up.w.strb='1;
      up.w.last=(sent==n-1);
      dr.b_valid=(ends>replies);
      @(posedge clk);
      if (up_aw_fire) aws++;
      if (dn_aw_fire) begin
        size=(n-assigned_beats<cap) ? n-assigned_beats : cap;
        if (size<=0 || dn_addr !== 32'h1000+4*assigned_beats ||
            dn_len !== 8'(size-1) || dn.aw.size !== 3'd2 ||
            dn.aw.id !== 2'd1 || dn.aw.burst !== axi_pkg::BURST_INCR)
          $fatal(1,"W%0d bad AW fragment=%0d addr=%h len=%0d",idx,fragments,dn_addr,dn_len);
        $display("  AW addr=%h beats=%0d",dn_addr,size);
        assigned_beats+=size; fragments++;
      end
      if (up_w_fire) sent++;
      if (dn_w_fire) begin
        boundary=((got+1)%cap==0 || got+1==n);
        if (got>=sent || got>=assigned_beats || dn_data !== 32'habc00000+got ||
            dn.w.strb !== 4'hf || dn_last !== boundary)
          $fatal(1,"W%0d bad beat=%0d data=%h last=%b expected_last=%b",idx,got+1,dn_data,dn_last,boundary);
        got++;
        if (dn_last) begin
          ends++;
          $display("  WLAST beat=%0d",got);
        end
      end
      if (dn_b_fire) replies++;
      if (up_b_fire) begin
        if (replies!=expected || up_bresp !== 2'b00 || ur.b.id !== 2'd1)
          $fatal(1,"W%0d early or incorrect B response, downstream B=%0d",idx,replies);
        completions++;
      end
      @(negedge clk);
    end
    up.aw_valid=0; up.w_valid=0; dr.b_valid=0;
    if (aws!=1 || sent!=n || got!=n || assigned_beats!=n ||
        fragments!=expected || ends!=expected || replies!=expected || completions!=1)
      $fatal(1,"W%0d count mismatch",idx);
    repeat(4) begin
      @(posedge clk);
      if (dn_aw_fire || dn_w_fire || up_b_fire) $fatal(1,"W%0d extra transfer",idx);
    end
    $display("PASS W%0d beats=%0d cap=%0d AW=%0d WLAST=%0d downstream_B=%0d upstream_B=%0d",
             idx,n,cap,fragments,ends,replies,completions);
  endtask

  initial begin
    $dumpfile("splitter_write.vcd");
    $dumpvars(0,tb_splitter_write);
    up='0; dr='0; case_id=0; len_limit=3;
    repeat(4) @(negedge clk);
    rst_n=1;
    run_write(1,4,4);
    run_write(2,16,4);
    run_write(3,10,4);
    run_write(4,16,1);
    $display("PASS 4/4 directed write cases");
    $finish;
  end
  initial #50000 $fatal(1,"Timeout in W%0d",case_id);
endmodule
