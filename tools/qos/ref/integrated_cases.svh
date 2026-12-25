// Level 3C. Observe both sides of the unchanged 32-entry W buffer.
bit integrated_mode;
wire cut_valid=dut.cut_req.w_valid, cut_ready=dut.cut_resp.w_ready;
wire cut_last=dut.cut_req.w.last;
wire [31:0] cut_data=dut.cut_req.w.data;
wire mem_valid=dn.w_valid, mem_ready=dr.w_ready;
wire [31:0] mem_data=dn.w.data, read_data=ur.r.data;
wire src_last=up.w.last;
wire read_last_fire=up_r_fire && up_r_last;
always @(posedge clk) if (integrated_mode && rst_n && imtu)
  $fdisplay(fd,"%0d,%0d,%0d,%b,%b,%b,%h,%b,%b,%b,%h,%b,%b,%b,%b,%b,%b,%h,%b,%b,%b,%b",
    case_id,$time,limit_i,cut_valid,cut_ready,cut_last,cut_data,
    mem_valid,mem_ready,dn_w_last,mem_data,dn_ar_fire,dn_r_fire,dn_r_last,
    up_r_fire,up_r_last,read_last_fire,read_data,dn_aw_fire,dn_b_fire,up_b_fire,isolate);

task automatic stalled_write(input int n);
  int sent,got,aw,resp,done,stalls,requests;
  sent=0; got=0; aw=0; resp=0; done=0; stalls=0; requests=0;
  up.aw.addr='h1000; up.aw.id=1; up.aw.size=2; up.aw.len=8'(n-1);
  up.aw.burst=axi_pkg::BURST_INCR; up.aw.cache=2; up.b_ready=1;
  dr.aw_ready=1; dr.b.id=1; dr.b.resp=axi_pkg::RESP_OKAY;
  while (done==0) begin
    up.aw_valid=(requests==0);
    up.w_valid=(sent<n); up.w.data=32'hca000001+sent;
    up.w.last=(sent==n-1); up.w.strb='1;
    dr.b_valid=(resp<aw && resp<got/4);
    // D1 holds the final memory beat. D2 drains three beats, then
    // fills all 32 slots. The first pop frees a slot on the next edge.
    if (n==8) dr.w_ready=(got!=7 || stalls>=3);
    else dr.w_ready=(got<3 || stalls>=2);
    @(posedge clk);
    if (up_aw_fire) requests++;
    if (up_w_fire) sent++;
    if (dn_aw_fire) begin
      if (dn.aw.addr!==32'h1000+16*aw || dn.aw.len!=3 || dn.aw.id!=1 ||
          dn.aw.size!=2 || dn.aw.burst!=axi_pkg::BURST_INCR) $fatal(1,"AW mismatch");
      aw++;
    end
    if ((n==8 && mem_valid && !mem_ready) ||
        (n==36 && cut_valid && !cut_ready && cut_data==32'hca000024)) stalls++;
    if (dn_w_fire) begin
      if (mem_data!==32'hca000001+got || dn.w.strb!='1 || dn_w_last!==(got%4==3))
        $fatal(1,"D%0d W mismatch at %0d",case_id,got+1);
      got++;
    end
    if (dn_b_fire) resp++;
    if (up_b_fire) begin
      if (ur.b.resp!=0 || ur.b.id!=1) $fatal(1,"B mismatch");
      done++;
    end
    @(negedge clk);
  end
  up='0; dr='0; drain();
  if (requests!=1 || sent!=n || got!=n || aw!=n/4 || resp!=aw || stalls!=3)
    $fatal(1,"D%0d write coverage mismatch",case_id);
  $display("D%0d W=%0d downstream_B=%0d upstream_B=%0d stalls=%0d",case_id,got,resp,done,stalls);
endtask

task automatic limit_read(input bit change_limit);
  int ar,requests,lasts;
  ar=0; requests=0; lasts=0;
  up.ar.addr='h1000; up.ar.id=1; up.ar.size=2; up.ar.len=7;
  up.ar.burst=axi_pkg::BURST_INCR; up.ar.cache=2;
  up.ar_valid=1; up.r_ready=1; dr.ar_ready=1;
  while (ar<2 || requests==0) begin
    @(posedge clk);
    if (up_ar_fire) requests++;
    if (dn_ar_fire) begin
      if (dn.ar.addr!==32'h1000+16*ar || dn.ar.len!=3 || dn.ar.id!=1 ||
          dn.ar.size!=2 || dn.ar.burst!=axi_pkg::BURST_INCR) $fatal(1,"AR mismatch");
      ar++;
    end
    @(negedge clk);
    if (requests>0) up.ar_valid=0;
  end
  if (ar!=2 || requests!=1) $fatal(1,"AR count");
  dr.r_valid=1; dr.r.id=1; dr.r.resp=axi_pkg::RESP_OKAY;
  for (int k=1;k<=8;k++) begin
    if (change_limit && k==5) limit_i=1;
    dr.r.data=32'hcb000000+k; dr.r.last=(k%4==0);
    @(posedge clk);
    if (!dn_r_fire || !up_r_fire || read_data!==dr.r.data ||
        ur.r.id!=1 || ur.r.resp!=0 || dn_ar_fire) $fatal(1,"R mismatch at %0d",k);
    if (read_last_fire) lasts++;
    @(negedge clk);
  end
  dr.r_valid=0; dr.r.last=0;
  // Bound observation after the eighth beat even if RLAST never arrives.
  drain();
  $display("D%0d AR=%0d beats=8 upstream_RLAST=%0d",case_id,ar,lasts);
endtask

task automatic run_integrated;
  fd=$fopen("integrated.csv","w");
  if (fd==0) $fatal(1,"Cannot open integrated.csv");
  $fdisplay(fd,"case,ns,limit,cv,cr,cl,cd,mv,mr,ml,md,ar,dr,dl,ur,ul,last_fire,data,aw,db,ub,isolate");
  up='0; dr='0;
  setup(1,1,1,240); stalled_write(8);
  setup(2,1,1,240); stalled_write(36);
  setup(3,1,1,240); limit_read(0);
  setup(4,1,1,240); limit_read(1);
  @(negedge clk);
  $fclose(fd);
  $display("DONE D1-D4");
endtask
