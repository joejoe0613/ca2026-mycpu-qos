// Included inside tb_ref. All DUT signals are sampled before the rising-edge update.
// B1-B3 use AR. B4 uses AW. Preserve every active cycle, including idle cycles.
bit budget_mode;
wire is_write = case_id==4;
wire [7:0] budget_left_raw = is_write ? w_left[0] : r_left[0];
wire [7:0] period_left = is_write ? w_period[0] : r_period[0];
wire spent = is_write ? w_spent : r_spent;
wire accepted = is_write ? aw_event : ar_event;
wire [11:0] charge_bytes = !accepted ? 12'd0 : (is_write ? aw_bytes : ar_bytes);
wire reload = (period_left==0);
wire counter_en = is_write ?
    dut.gen_regions[0].i_ax_rt_unit_counter_write.budget_en :
    dut.gen_regions[0].i_ax_rt_unit_counter_read.budget_en;
wire charged = counter_en && !reload;
wire overflow = is_write ?
    dut.gen_regions[0].i_ax_rt_unit_counter_write.budget_overflow :
    dut.gen_regions[0].i_ax_rt_unit_counter_read.budget_overflow;
logic prev_iso;
wire first_iso = isolate && !prev_iso;
always @(posedge clk) begin
  prev_iso <= rst_n && isolate;
  if (budget_mode && rst_n && imtu) begin
    if (bypassed || ar_event!==dn_ar_fire || aw_event!==dn_aw_fire ||
        (is_write ? ar_event : aw_event))
      $fatal(1,"B%0d mismatch between counter and memory address handshakes",case_id);
    $fdisplay(fd,"%0d,B%0d,%b,%0d,%b,%b,%0d,%0d,%b,%b",
      cycle,case_id,accepted,charge_bytes,charged,reload,budget_left_raw,period_left,spent,isolate);
    if (accepted || reload || first_iso)
      $display("B%0d t=%0t accept=%b bytes=%0d charged=%b reload=%b raw=%0d P=%0d spent=%b isolate=%b first_iso=%b",
        case_id,$time,accepted,charge_bytes,charged,reload,budget_left_raw,period_left,spent,isolate,first_iso);
  end
end

task automatic check_recovery;
  if (!isolate || !spent) $fatal(1,"B%0d missing isolate",case_id);
  while (!reload) begin
    if (!spent || !isolate) $fatal(1,"B%0d early release",case_id);
    @(negedge clk);
  end
  @(negedge clk);
  if (spent || isolate || budget_left_raw!==budget || period_left!=63)
    $fatal(1,"B%0d bad reload",case_id);
  repeat(5) @(negedge clk);
  if (isolated) $fatal(1,"B%0d isolated did not clear",case_id);
endtask

// Two one-beat fragments. The second should reach the tail on the first
// isolation request cycle, before the isolation state machine has drained.
task automatic first_isolation_write;
  int sent,got,aw_in,aw_out,replies,done;
  sent=0;got=0;aw_in=0;aw_out=0;replies=0;done=0;
  limit_i=0;
  up.aw.addr='h1000;up.aw.id=1;up.aw.size=2;up.aw.len=1;
  up.aw.burst=axi_pkg::BURST_INCR;up.aw.cache=2;up.b_ready=1;
  dr.aw_ready=1;dr.w_ready=1;dr.b.id=1;dr.b.resp=axi_pkg::RESP_OKAY;
  while(done==0) begin
    up.aw_valid=(aw_in==0);up.w_valid=(sent<2);
    up.w.data=32'hbc000001+sent;up.w.strb='1;up.w.last=(sent==1);
    dr.b_valid=(replies<aw_out && replies<got);
    @(posedge clk);
    if(up_aw_fire) aw_in++;
    if(up_w_fire) sent++;
    if(first_iso && !dn_aw_fire)
      $fatal(1,"B4 coverage miss: no AW handshake on first isolate edge");
    if(dn_aw_fire) begin
      if(aw_out>=2 || dn.aw.addr!==32'h1000+4*aw_out || dn.aw.len!==0 ||
         dn.aw.size!==2 || dn.aw.id!==2'd1 || charge_bytes!=4)
        $fatal(1,"B4 unexpected AW");
      if(aw_out==0 && (!charged || spent || budget_left_raw!=4))
        $fatal(1,"B4 first AW did not use last four bytes");
      if(aw_out==1 && (!first_iso || !spent || charged || budget_left_raw!=0))
        $fatal(1,"B4 expected second AW on first isolate edge without a charge");
      aw_out++;
    end
    if(dn_w_fire) begin
      if(got>=sent || dn.w.data!==32'hbc000001+got || !dn.w.last || dn.w.strb!==4'hf)
        $fatal(1,"B4 W mismatch");
      got++;
    end
    if(dn_b_fire) replies++;
    if(up_b_fire) begin
      if(replies!=2 || ur.b.id!==2'd1 || ur.b.resp!==0) $fatal(1,"B4 B mismatch");
      done++;
    end
    @(negedge clk);
  end
  up.aw_valid=0;up.w_valid=0;dr.b_valid=0;
  drain();
  if(aw_in!=1 || aw_out!=2 || sent!=2 || got!=2 || w_left!=0 || r_left!=4)
    $fatal(1,"B4 count or budget mismatch");
endtask

task automatic run_budget;
  setup(1,1,1,32);
  read8(1,1);
  if(r_left!=0 || overflow) $fatal(1,"B1 expected exact exhaustion");
  check_recovery();
  setup(2,1,1,24);
  read8(1,1);
  if(r_left!=248 || !overflow) $fatal(1,"B2 expected 8-bit underflow");
  check_recovery();
  setup(3,1,1,64);
  while(r_period!=1) @(negedge clk);
  read8(1,1);
  if(r_left!=64 || r_spent) $fatal(1,"B3 reload did not take priority");
  setup(4,1,1,4);
  first_isolation_write();
  check_recovery();
endtask
