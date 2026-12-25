// One upstream INCR transaction per reset. The slave responds to observed
// addresses only. No split rule or error prediction drives the stimulus.
int support_fd;
bit read_split, read_error;

task automatic sweep_one(input int txn, cache, len, lim, input bit wr);
  int addr[16], flen[16], first[16], finish[16];
  int nf, reqs, sent, got, part, within_frag, replies, beats, lasts;
  int response, started, ended, ticks;
  bit done, split_seen, error_seen;
  logic [31:0] word0;
  setup(txn,1,1,240);
  limit_i=8'(lim);
  nf=0; reqs=0; sent=0; got=0; part=0; within_frag=0; replies=0;
  beats=0; lasts=0; done=0; ticks=0; response=-1; started=-1; ended=-1;
  word0=32'hc0000000+(txn<<8);
  up.aw.addr='h1000; up.aw.id=1; up.aw.size=2; up.aw.len=8'(len);
  up.aw.burst=axi_pkg::BURST_INCR; up.aw.cache=4'(cache);
  up.ar.addr='h1000; up.ar.id=1; up.ar.size=2; up.ar.len=8'(len);
  up.ar.burst=axi_pkg::BURST_INCR; up.ar.cache=4'(cache);
  up.r_ready=1; up.b_ready=1;
  dr.aw_ready=1; dr.ar_ready=1; dr.w_ready=1;
  dr.r.id=1; dr.b.id=1;
  while (!done) begin
    up.aw_valid=wr && reqs==0;
    up.ar_valid=!wr && reqs==0;
    up.w_valid=wr && sent<=len;
    up.w.data=word0+sent; up.w.strb='1; up.w.last=(sent==len);
    dr.r_valid=!wr && part<nf;
    dr.r.data=word0+got;
    dr.r.last=0;
    if (dr.r_valid) dr.r.last=(within_frag==flen[part]);
    dr.b_valid=wr && replies<part && replies<nf;
    @(posedge clk);
    ticks++;
    if (ticks>120 || isolate || bypassed) $fatal(1,"txn %0d timeout or mode error",txn);
    if (wr ? (dn_ar_fire || up_r_fire) : (dn_aw_fire || dn_w_fire || up_b_fire))
      $fatal(1,"txn %0d wrong channel",txn);
    if (up_aw_fire || up_ar_fire) begin reqs++; started=cycle; end
    if (up_w_fire) sent++;
    if (dn_ar_fire || dn_aw_fire) begin
      if (nf>=16 || dn_len>15) $fatal(1,"txn %0d invalid AX",txn);
      if (wr ? (dn.aw.id!=1 || dn.aw.size!=2 || dn.aw.burst!=axi_pkg::BURST_INCR) :
               (dn.ar.id!=1 || dn.ar.size!=2 || dn.ar.burst!=axi_pkg::BURST_INCR))
        $fatal(1,"txn %0d AX metadata",txn);
      addr[nf]=dn_addr; flen[nf]=int'(dn_len); first[nf]=cycle; nf++;
    end
    if (dn_r_fire || dn_w_fire) begin
      if (part>=nf || got>len) $fatal(1,"txn %0d data outside fragment",txn);
      if (wr && (dn.w.data!==word0+got || dn.w.strb!='1 || dn_w_last!==(within_frag==flen[part])))
        $fatal(1,"txn %0d W beat %0d",txn,got);
      got++;
      if (within_frag==flen[part]) begin
        if (!wr) finish[part]=cycle;
        part++; within_frag=0;
      end else within_frag++;
    end
    if (dn_b_fire) begin finish[replies]=cycle; replies++; end
    if (up_r_fire) begin
      if (ur.r.id!=1 || (beats>0 && response!=int'(ur.r.resp)) ||
          (ur.r.resp==0 && ur.r.data!==word0+beats) || ur.r.last!==(beats==len))
        $fatal(1,"txn %0d R beat %0d",txn,beats);
      response=int'(ur.r.resp); beats++;
      if (ur.r.last) begin lasts++; done=1; end
    end
    if (up_b_fire) begin
      if (ur.b.id!=1) $fatal(1,"txn %0d BID",txn);
      response=int'(ur.b.resp); beats=sent; lasts++; done=1;
    end
    ended=cycle;
    @(negedge clk);
  end
  if (reqs!=1 || beats!=len+1 || lasts!=1 || part!=nf || within_frag!=0 ||
      (wr && replies!=nf) || (nf==0 ? (got!=0 || response!=2) : (got!=beats || response!=0)))
    $fatal(1,"txn %0d transfer counts or response",txn);
  up='0; dr.r_valid=0; dr.b_valid=0; up.r_ready=1; up.b_ready=1;
  drain();
  // -1 is a sentinel for a locally rejected burst with no downstream AX.
  if (nf==0)
    $fdisplay(fd,"%s,%0d,%0d,%0d,%0d,-1,-1,-1,%0d,%0d,%0d,%0d,%0d",
      wr?"W":"R",cache,len,lim,txn,started,ended,beats,response,lasts);
  for (int f=0;f<nf;f++)
    $fdisplay(fd,"%s,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",
      wr?"W":"R",cache,len,lim,txn,f,addr[f],flen[f],first[f],finish[f],beats,response,lasts);
  if (cache==0) begin
    split_seen=nf>1; error_seen=response==2;
    if (!wr) begin read_split=split_seen; read_error=error_seen; end
    else begin
      if (split_seen!=read_split || error_seen!=read_error)
        $fatal(1,"R/W support disagreement len=%0d limit=%0d",len,lim);
      $fdisplay(support_fd,"%0d,%0d,0,%b,%b",len,lim,split_seen,error_seen);
    end
  end
endtask

task automatic run_sweep;
  int txn;
  txn=0; up='0; dr='0;
  fd=$fopen("split.csv","w"); support_fd=$fopen("support.csv","w");
  if (fd==0 || support_fd==0) $fatal(1,"Cannot open sweep outputs");
  $fdisplay(fd,"dir,cache,len,len_limit,txn,frag_index,addr,frag_len,start_cycle,end_cycle,upstream_beats,upstream_resp,upstream_last_count");
  $fdisplay(support_fd,"len,len_limit,cache,split,slverr");
  for (int c=2;c>=0;c-=2) begin
    for (int l=0;l<16;l++) for (int m=0;m<16;m++) begin
      txn++; sweep_one(txn,c,l,m,0);
      txn++; sweep_one(txn,c,l,m,1);
    end
    $display("DONE cache=%0d cases=512",c);
  end
  $fclose(fd); $fclose(support_fd);
  $display("DONE sweep 1024");
endtask
