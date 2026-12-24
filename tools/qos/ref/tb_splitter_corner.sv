`timescale 1ns/1ps
`include "axi/typedef.svh"

module tb_splitter_corner;
  typedef logic [31:0] addr_t;
  typedef logic [31:0] data_t;
  typedef logic [3:0] strb_t;
  typedef logic [1:0] id_t;
  typedef logic [0:0] user_t;
  `AXI_TYPEDEF_ALL(axi, addr_t, id_t, data_t, strb_t, user_t)
  logic clk=0, rst_n=0;
  logic [7:0] len_limit=3;
  int case_id, beat, fd, findings=0;
  axi_req_t up, dn;
  axi_resp_t ur, dr;
  always #5 clk=~clk;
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

  wire dn_w_valid=dn.w_valid, dn_w_ready=dr.w_ready, dn_w_last=dn.w.last;
  wire up_w_last=up.w.last, dn_w_fire=dn_w_valid && dn_w_ready;
  wire [31:0] dn_w_data=dn.w.data;
  wire dn_ar_fire=dn.ar_valid && dr.ar_ready, dn_r_last=dr.r.last;
  wire up_r_valid=ur.r_valid, up_r_ready=up.r_ready, up_r_last=ur.r.last;
  wire up_r_fire=up_r_valid && up_r_ready;
  wire [31:0] up_r_data=ur.r.data;
  wire up_b_valid=ur.b_valid, up_b_ready=up.b_ready;
  wire dn_b_fire=dr.b_valid && dn.b_ready, up_b_fire=up_b_valid && up_b_ready;
  wire [1:0] up_b_resp=ur.b.resp;
  wire [7:0] dn_ar_len=dn.ar.len;
  wire [31:0] dn_ar_addr=dn.ar.addr;

  always @(posedge clk) if (rst_n)
    $fdisplay(fd,"%0d,%0d,%0d,%0d,%b,%b,%b,%b,%b,%h,%b,%b,%b,%b,%b,%h,%b,%b,%b,%b,%h",
      $time,case_id,beat,len_limit,dn_ar_fire,up_w_last,dn_w_valid,dn_w_ready,dn_w_last,dn_w_data,
      dr.r_valid && dn.r_ready,dn_r_last,up_r_valid,up_r_ready,up_r_last,up_r_data,
      dn_b_fire,up_b_valid,up_b_ready,up_b_fire,up_b_resp);

  // Drive at falling edges and sample at rising edges. Reset isolates each case.
  task automatic start_case(input int idx, input bit wr);
    int count;
    @(negedge clk);
    rst_n=0; up='0; dr='0; beat=0; len_limit=3; case_id=idx;
    repeat(3) @(negedge clk);
    rst_n=1;
    @(negedge clk);
    up.b_ready=1; up.r_ready=1;
    up.aw.addr='h1000; up.aw.id=1; up.aw.len=7; up.aw.size=2;
    up.aw.burst=axi_pkg::BURST_INCR; up.aw.cache=2;
    up.ar.addr='h1000; up.ar.id=1; up.ar.len=7; up.ar.size=2;
    up.ar.burst=axi_pkg::BURST_INCR; up.ar.cache=2;
    up.aw_valid=wr; up.ar_valid=!wr; dr.aw_ready=1; dr.ar_ready=1;
    count=0;
    while (count<2 || up.aw_valid || up.ar_valid) begin
      bit ack;
      @(posedge clk);
      ack=wr ? ur.aw_ready : ur.ar_ready;
      if (wr ? dn.aw_valid : dn.ar_valid) begin
        if ((wr ? dn.aw.addr : dn.ar.addr) !== 32'h1000+16*count ||
            (wr ? dn.aw.len : dn.ar.len) !== 8'd3 ||
            (wr ? dn.aw.id : dn.ar.id) !== 2'd1 || count>=2)
          $fatal(1,"C%0d unexpected address fragment",idx);
        count++;
      end
      @(negedge clk);
      if (ack) begin up.aw_valid=0; up.ar_valid=0; end
    end
  endtask

  task automatic finish_case;
    up.r_ready=1; up.b_ready=1;
    repeat(4) begin
      @(posedge clk);
      if (up_r_fire || up_b_fire || dn.ar_valid || dn.aw_valid || dn.w_valid)
        $fatal(1,"C%0d extra transfer",case_id);
    end
  endtask

  task automatic write_case(input int idx);
    bit changed, first_last;
    int replies;
    axi_b_chan_t held;
    changed=0; first_last=0; replies=0;
    start_case(idx,1);
    up.w_valid=1; up.w.strb='1; dr.w_ready=1;
    for (int i=1;i<=8;i++) begin
      beat=i; up.w.data=32'hca000000+i; up.w.last=(i==8);
      if (idx==1 && i==8) begin
        dr.w_ready=0;
        for (int k=0;k<3;k++) begin
          @(posedge clk);
          if (!dn_w_valid || ur.w_ready || dn.w.data!==up.w.data || dn.w.strb!==4'hf)
            $fatal(1,"C1 stalled W payload or handshake error");
          if (k==0) first_last=dn_w_last;
          if (dn_w_last!==first_last) changed=1;
          $display("C1 stall t=%0t WVALID=1 WREADY=0 WLAST=%b",$time,dn_w_last);
          @(negedge clk);
        end
        dr.w_ready=1;
      end
      @(posedge clk);
      if (!dn_w_fire || !ur.w_ready || dn.w.data!==up.w.data ||
          dn.w.strb!==4'hf || dn_w_last!==(i==4 || i==8))
        $fatal(1,"C%0d invalid accepted W beat %0d",idx,i);
      if (idx==1 && i==8) begin
        if (first_last!==dn_w_last) changed=1;
        $display("C1 first_stall_last=%b accepted_last=%b changed_through_accept=%b",
          first_last,dn_w_last,changed);
        if (changed) findings++;
      end
      @(negedge clk);
    end
    up.w_valid=0; up.w.last=0; beat=0;
    dr.b.id=1; dr.b.resp=axi_pkg::RESP_OKAY; dr.b_valid=1;
    @(posedge clk);
    if (!dn_b_fire || up_b_valid) $fatal(1,"C%0d first B handling",idx);
    @(negedge clk);
    if (idx==4) begin
      up.b_ready=0;
      for (int k=0;k<3;k++) begin
        @(posedge clk);
        if (k==0) held=ur.b;
        if (!up_b_valid || ur.b!==held || dn_b_fire || up_b_fire)
          $fatal(1,"C4 B hold error");
        @(negedge clk);
      end
      up.b_ready=1;
    end
    @(posedge clk);
    if (!dn_b_fire || !up_b_fire || ur.b.id!==2'd1 || up_b_resp!==2'b00)
      $fatal(1,"C%0d last B handling",idx);
    if (idx==4 && ur.b!==held) $fatal(1,"C4 B changed at acceptance");
    replies++;
    @(negedge clk);
    dr.b_valid=0;
    finish_case();
    if (idx==4) $display("PASS C4 B held 3 cycles, upstream_B=%0d",replies);
  endtask

  task automatic read_case(input int idx);
    int lasts, last_at;
    axi_r_chan_t held;
    lasts=0; last_at=0;
    start_case(idx,0);
    dr.r_valid=1; dr.r.id=1; dr.r.resp=axi_pkg::RESP_OKAY;
    for (int i=1;i<=8;i++) begin
      // Both ARs have been accepted. Only the last fragment is outstanding.
      if (idx==2 && i==5) len_limit=1;
      beat=i; dr.r.data=32'hcb000000+i; dr.r.last=(i==4 || i==8);
      if (idx==3 && dr.r.last) begin
        up.r_ready=0;
        for (int k=0;k<3;k++) begin
          @(posedge clk);
          if (k==0) held=ur.r;
          if (!up_r_valid || dn.r_ready || ur.r!==held || up_r_last!==(i==8))
            $fatal(1,"C3 R hold error beat %0d",i);
          @(negedge clk);
        end
        up.r_ready=1;
      end
      @(posedge clk);
      if (!up_r_fire || !dn.r_ready || up_r_data!==dr.r.data ||
          ur.r.id!==2'd1 || ur.r.resp!==2'b00)
        $fatal(1,"C%0d invalid R beat %0d",idx,i);
      if (idx==3 && dr.r.last && ur.r!==held) $fatal(1,"C3 R changed at acceptance");
      if (up_r_last) begin lasts++; last_at=i; end
      @(negedge clk);
    end
    dr.r_valid=0; dr.r.last=0; beat=0;
    finish_case();
    $display("C%0d upstream_beats=8 upstream_RLAST=%0d last_at=%0d",idx,lasts,last_at);
    if (lasts!=1 || last_at!=8) begin
      if (idx==2) findings++;
      else $fatal(1,"C%0d incorrect RLAST",idx);
    end
    if (idx==3) $display("PASS C3 R held 3 cycles at beats 4 and 8");
    if (idx==0) $display("PASS control fixed limit");
  endtask

  initial begin
    $timeformat(-9,0," ns",0);
    fd=$fopen("corner.csv","w");
    if (!fd) $fatal(1,"Cannot open corner.csv");
    $fdisplay(fd,"ns,case_id,beat,limit,dn_ar_fire,up_w_last,dn_w_valid,dn_w_ready,dn_w_last,dn_w_data,dn_r_fire,dn_r_last,up_r_valid,up_r_ready,up_r_last,up_r_data,dn_b_fire,up_b_valid,up_b_ready,up_b_fire,up_b_resp");
    $dumpfile("corner.vcd"); $dumpvars(0,tb_splitter_corner);
    up='0; dr='0; case_id=0; beat=0;
    read_case(0);
    write_case(1);
    read_case(2);
    read_case(3);
    write_case(4);
    @(negedge clk);
    $fclose(fd);
    $display("DONE C1-C4 observations=%0d (inspect C1 and C2)",findings);
    $finish;
  end
  initial #20000 $fatal(1,"Timeout C%0d beat %0d",case_id,beat);
endmodule
