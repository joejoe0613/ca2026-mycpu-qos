`timescale 1ns/1ps
`include "axi/typedef.svh"

// Level 3A. One manager, one region, one upstream burst per reset.
module tb_ref;
  typedef logic [31:0] addr_t;
  typedef logic [31:0] data_t;
  typedef logic [3:0] strb_t;
  typedef logic [1:0] id_t;
  typedef logic [0:0] user_t;
  `AXI_TYPEDEF_ALL(axi, addr_t, id_t, data_t, strb_t, user_t)
  typedef struct packed {
    logic [7:0] idx;
    addr_t start_addr;
    addr_t end_addr;
  } rule_t;
  rule_t [0:0] rules;
  assign rules[0]='{idx:0,start_addr:32'h1000,end_addr:32'h2000};
  logic clk=0, rst_n=0, enable_rt=0, imtu=0;
  logic [7:0] limit_i=3, budget=64;
  logic bypassed, isolate, isolated, rd_err, wr_err;
  logic [0:0][7:0] r_left,w_left,r_period,w_period;
  logic [4:0] w_pending;
  logic [2:0] aw_pending;
  int case_id=0, cycle=0, fd;
  axi_req_t up,dn;
  axi_resp_t ur,dr;
  always #5 clk=~clk;
  axi_rt_unit #(
    .AddrWidth(32),.DataWidth(32),.IdWidth(2),.UserWidth(1),
    .NumPending(8),.WBufferDepth(32),.NumAddrRegions(1),.NumRules(1),
    .PeriodWidth(8),.BudgetWidth(8),.CutSplitterPaths(0),
    .DisableSplitChecks(0),.CutDecErrors(0),.rt_rule_t(rule_t),
    .aw_chan_t(axi_aw_chan_t),.w_chan_t(axi_w_chan_t),.b_chan_t(axi_b_chan_t),
    .ar_chan_t(axi_ar_chan_t),.r_chan_t(axi_r_chan_t),
    .axi_req_t(axi_req_t),.axi_resp_t(axi_resp_t)
  ) dut (
    .clk_i(clk),.rst_ni(rst_n),.slv_req_i(up),.slv_resp_o(ur),
    .mst_req_o(dn),.mst_resp_i(dr),.rt_enable_i(enable_rt),
    .rt_bypassed_o(bypassed),.len_limit_i(limit_i),
    .num_w_pending_o(w_pending),.num_aw_pending_o(aw_pending),
    .rt_rule_i(rules),.w_decode_error_o(wr_err),.r_decode_error_o(rd_err),
    .imtu_enable_i(imtu),.imtu_abort_i(1'b0),
    .w_budget_i(budget),.w_budget_left_o(w_left),.w_period_i(8'd63),
    .w_period_left_o(w_period),.r_budget_i(budget),.r_budget_left_o(r_left),
    .r_period_i(8'd63),.r_period_left_o(r_period),
    .isolate_o(isolate),.isolated_o(isolated)
  );
  wire up_ar_fire=up.ar_valid && ur.ar_ready;
  wire dn_ar_fire=dn.ar_valid && dr.ar_ready;
  wire up_aw_fire=up.aw_valid && ur.aw_ready;
  wire dn_aw_fire=dn.aw_valid && dr.aw_ready;
  wire up_w_fire=up.w_valid && ur.w_ready;
  wire dn_w_fire=dn.w_valid && dr.w_ready;
  wire dn_b_fire=dr.b_valid && dn.b_ready;
  wire up_b_fire=ur.b_valid && up.b_ready;
  wire up_r_fire=ur.r_valid && up.r_ready;
  wire dn_r_fire=dr.r_valid && dn.r_ready;
  wire [31:0] dn_addr=dn.aw_valid ? dn.aw.addr : dn.ar.addr;
  wire [7:0] dn_len=dn.aw_valid ? dn.aw.len : dn.ar.len;
  wire dn_w_last=dn.w.last, up_r_last=ur.r.last, dn_r_last=dr.r.last;
  wire r_spent=dut.r_isolate[0],w_spent=dut.w_isolate[0];
  wire ar_event=dut.ar_happening,aw_event=dut.aw_happening;
  wire [11:0] ar_bytes=dut.ar_bytes,aw_bytes=dut.aw_bytes;

  `include "budget_cases.svh"

  `include "integrated_cases.svh"

  bit sweep_mode;
  `include "sweep_cases.svh"

  // Samples before the counter update. The following row shows its effect.
  always @(posedge clk) begin
    cycle<=cycle+1;
    if (rst_n) begin
      if (!sweep_mode && !budget_mode && !integrated_mode) $fdisplay(fd,"%0d,%0d,%0d,%b,%b,%b,%b,%b,%b,%b,%b,%h,%0d,%b,%0d,%b,%0d,%0d,%0d,%0d,%0d,%b,%b,%b,%b,%b,%b,%b,%b,%b,%b,%b",
        cycle,$time,case_id,enable_rt,bypassed,imtu,isolated,isolate,
        up_ar_fire,dn_ar_fire,dn_aw_fire,dn_addr,dn_len,ar_event,ar_event?ar_bytes:0,
        aw_event,aw_event?aw_bytes:0,r_left,w_left,r_period,w_period,r_spent,w_spent,
        dn_r_fire,up_r_fire,up_r_last,up_aw_fire,up_w_fire,dn_w_fire,dn_w_last,dn_b_fire,up_b_fire);
      if (!bypassed && ((ar_event && rd_err)||(aw_event && wr_err)))
        $fatal(1,"Case %0d region decode failure",case_id);
    end
  end

  task automatic setup(input int id,input bit active,input bit regulate,input int bytes);
    @(negedge clk);
    rst_n=0; enable_rt=0; imtu=0; up='0; dr='0;
    case_id=id; limit_i=3; budget=8'(bytes);
    repeat (4) @(negedge clk);
    rst_n=1; enable_rt=active;
    repeat (2) @(negedge clk);
    while ((bypassed != (!active))||isolated) @(negedge clk);
    repeat (3) @(negedge clk);
    imtu=regulate;
    repeat (3) @(negedge clk);
    if (bypassed != (!active) || isolate || isolated) $fatal(1,"Mode not ready");
    if (regulate && (r_left!=budget || w_left!=budget || r_period<32))
      $fatal(1,"Budget or period initialization error");
    if (!sweep_mode) $display("START case %0d t=%0t bypass=%b imtu=%b budget=%0d",id,$time,bypassed,imtu,budget);
  endtask

  task automatic drain;
    repeat (4) begin
      @(posedge clk);
      if (dn_ar_fire || dn_aw_fire || dn_w_fire || up_r_fire || up_b_fire)
        $fatal(1,"A%0d unexpected extra transfer",case_id);
    end
    @(negedge clk);
  endtask

  // Accept consecutive addresses, then return one R beat per cycle.
  task automatic read8(input bit active,input bit regulate);
    int count,nfrag,beats,lasts,accepted;
    count=0; lasts=0; accepted=0;
    nfrag=active ? 2 : 1; beats=8/nfrag;
    up.ar.addr='h1000; up.ar.id=1; up.ar.size=2; up.ar.len=7;
    up.ar.burst=axi_pkg::BURST_INCR; up.ar.cache=2;
    up.ar_valid=1; up.r_ready=1; dr.ar_ready=1;
    while(count<nfrag || accepted==0) begin
      @(posedge clk);
      if(up_ar_fire) accepted++;
      if(dn_ar_fire) begin
        if(count>=nfrag || dn.ar.addr!==32'h1000+4*beats*count ||
           dn.ar.id!==2'd1 || dn.ar.size!==2 || dn.ar.len!==8'(beats-1) ||
           dn.ar.burst!==axi_pkg::BURST_INCR) $fatal(1,"Unexpected AR");
        if(active && (!ar_event || ar_bytes!=12'(beats*4))) $fatal(1,"AR accounting event");
        $display(" AR addr=%h beats=%0d r_before=%0d",dn.ar.addr,beats,r_left);
        count++;
      end
      @(negedge clk);
      if(accepted>0) up.ar_valid=0;
    end
    if(accepted!=1) $fatal(1,"Upstream AR count");
    dr.r_valid=1; dr.r.id=1; dr.r.resp=axi_pkg::RESP_OKAY;
    for(int i=1;i<=8;i++) begin
      dr.r.data=32'hca000000+i; dr.r.last=(i%beats==0);
      do @(posedge clk); while(!dn_r_fire);
      if(!up_r_fire || ur.r.data!==dr.r.data || ur.r.resp!==0 ||
         ur.r.id!==2'd1 || ur.r.last!==(i==8)) $fatal(1,"Bad R beat %0d",i);
      if(ur.r.last) lasts++;
      @(negedge clk);
    end
    dr.r_valid=0; dr.r.last=0;
    drain();
    if(lasts!=1 || w_left!=budget || r_left!=((budget_mode && case_id==3) ? budget :
        (regulate ? budget-8'd32 : budget)))
      $fatal(1,"A%0d unexpected RLAST or budget R=%0d W=%0d",case_id,r_left,w_left);
    if (!budget_mode) $display("PASS A%0d AR=%0d beats=8 upstream_RLAST=%0d R=%0d W=%0d",case_id,count,lasts,r_left,w_left);
  endtask

  // AW and W may arrive together. Never wait for a downstream AW before
  // sending W into the unit, because its write buffer waits for a fragment.
  task automatic write8;
    int aw_in,aw_out,sent,got,ends,replies,done;
    aw_in=0;aw_out=0;sent=0;got=0;ends=0;replies=0;done=0;
    up.aw.addr='h1000; up.aw.id=1; up.aw.size=2; up.aw.len=7;
    up.aw.burst=axi_pkg::BURST_INCR; up.aw.cache=2; up.b_ready=1;
    dr.aw_ready=1;dr.w_ready=1;dr.b.id=1;dr.b.resp=axi_pkg::RESP_OKAY;
    while(done==0) begin
      up.aw_valid=(aw_in==0); up.w_valid=(sent<8);
      up.w.data=32'hcb000001+sent; up.w.last=(sent==7); up.w.strb='1;
      dr.b_valid=(replies<ends && replies<aw_out);
      @(posedge clk);
      if(up_aw_fire) aw_in++;
      if(up_w_fire) sent++;
      if(dn_aw_fire) begin
        if(aw_out>=2 || dn.aw.addr!==32'h1000+16*aw_out || dn.aw.len!==3 ||
           dn.aw.size!==2 || dn.aw.burst!==axi_pkg::BURST_INCR || dn.aw.id!==2'd1 ||
           !aw_event || aw_bytes!=16) $fatal(1,"Unexpected AW");
        $display(" AW addr=%h beats=4 w_before=%0d",dn.aw.addr,w_left);
        aw_out++;
      end
      if(dn_w_fire) begin
        if(got>=sent || dn.w.data!==32'hcb000001+got ||
           dn.w.strb!==4'hf || dn.w.last!==((got%4)==3)) $fatal(1,"Bad W beat %0d",got+1);
        got++;
        if(dn.w.last) ends++;
      end
      if(dn_b_fire) replies++;
      if(up_b_fire) begin
        if(replies!=2 || ur.b.id!==2'd1 || ur.b.resp!==0) $fatal(1,"Bad upstream B");
        done++;
      end
      @(negedge clk);
    end
    up.w_valid=0; up.aw_valid=0; dr.b_valid=0;
    drain();
    if(aw_in!=1 || aw_out!=2 || sent!=8 || got!=8 || ends!=2 ||
       replies!=2 || done!=1 || w_left!=32 || r_left!=64 || w_pending!=0 || aw_pending!=0)
      $fatal(1,"A4 write count, buffer or budget mismatch R=%0d W=%0d",r_left,w_left);
    $display("PASS A4 AW=2 WLAST=2 downstream_B=2 upstream_B=1 R=%0d W=%0d",r_left,w_left);
  endtask

  task automatic recovery;

    if(!isolate || !r_spent || w_spent || r_left!=0) $fatal(1,"Missing isolation request");

    while(r_period!=0) begin
      if(!isolate || !r_spent) $fatal(1,"Early release");
      @(negedge clk);

    end
    if(!isolate) $fatal(1,"Early release at period zero");
    @(negedge clk);
    if(r_period!=63 || r_left!=budget || isolate || r_spent) $fatal(1,"Reload failed");
    $display("PASS A5 reload R=%0d period=%0d isolate=%b",r_left,r_period,isolate);
    repeat(5) @(negedge clk);
    if(isolated) $fatal(1,"Isolation did not drain");
  endtask

  initial begin
    $timeformat(-9,0," ns",0);
    budget_mode=$test$plusargs("budget");
    integrated_mode=$test$plusargs("integrated");
    sweep_mode=$test$plusargs("sweep");
    if (sweep_mode) begin
      run_sweep();
      $finish;
      forever @(posedge clk);
    end
    if (integrated_mode) $dumpfile("integrated.vcd");
    else if (budget_mode) $dumpfile("budget.vcd");
    else $dumpfile("unit_smoke.vcd");
    $dumpvars(0,tb_ref);
    if (integrated_mode) begin
      run_integrated();
      $finish;
      forever @(posedge clk);
    end
    if (budget_mode) begin
      fd=$fopen("budget.csv","w");
      if(fd==0) $fatal(1,"Cannot open budget.csv");
      $fdisplay(fd,"cycle,txn,accepted,charge_bytes,charged,reload,budget_left_raw,period_left,spent,isolate");
      up='0; dr='0;
      run_budget();
      @(negedge clk);
      $fclose(fd);
      $display("DONE B1-B4");
      $finish;
      forever @(posedge clk);
    end
    fd=$fopen("unit_smoke.csv","w");
    if(fd==0) $fatal(1,"Cannot open unit_smoke.csv");
    $fdisplay(fd,"cycle,ns,case_id,rt_enable,bypassed,imtu,isolated,isolate,up_ar,dn_ar,dn_aw,addr,len,ar_event,ar_bytes,aw_event,aw_bytes,r_left,w_left,r_period,w_period,r_spent,w_spent,dn_r,up_r,up_rlast,up_aw,up_w,dn_w,dn_wlast,dn_b,up_b");
    up='0;dr='0;
    setup(1,0,0,64);read8(0,0);
    setup(2,1,0,64);read8(1,0);
    setup(3,1,1,64);read8(1,1);
    setup(4,1,1,64);write8();
    setup(5,1,1,32);read8(1,1);recovery();
    @(negedge clk);
    $fclose(fd);
    $display("PASS 5/5 integrated smoke cases");
    $finish;
  end
  initial begin
    if ($test$plusargs("sweep")) #2000000; else #30000;
    $fatal(1,"Timeout A%0d bypass=%b isolate=%b isolated=%b",case_id,bypassed,isolate,isolated);
  end
endmodule
