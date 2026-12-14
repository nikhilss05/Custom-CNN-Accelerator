`timescale 1ns/1ps
module tb_multi;
  reg aclk=0, aresetn=0; always #20 aclk=~aclk;   // 25 MHz
  reg [31:0] awaddr=0, wdata=0, araddr=0; reg awvalid=0,wvalid=0,bready=0,arvalid=0,rready=0; reg [3:0] wstrb=4'hF;
  wire awready,wready,bvalid,arready,rvalid; wire [1:0] bresp,rresp; wire [31:0] rdata;
  reg [31:0] sd=0; reg sv=0, sl=0; wire sr; wire [31:0] md; wire mv, ml; reg mr=1;
  v2_cnn_top dut(.aclk(aclk),.aresetn(aresetn),.s_axi_lite_awaddr(awaddr),.s_axi_lite_awvalid(awvalid),.s_axi_lite_awready(awready),
    .s_axi_lite_wdata(wdata),.s_axi_lite_wstrb(wstrb),.s_axi_lite_wvalid(wvalid),.s_axi_lite_wready(wready),.s_axi_lite_bresp(bresp),
    .s_axi_lite_bvalid(bvalid),.s_axi_lite_bready(bready),.s_axi_lite_araddr(araddr),.s_axi_lite_arvalid(arvalid),.s_axi_lite_arready(arready),
    .s_axi_lite_rdata(rdata),.s_axi_lite_rresp(rresp),.s_axi_lite_rvalid(rvalid),.s_axi_lite_rready(rready),
    .s_axis_tdata(sd),.s_axis_tvalid(sv),.s_axis_tready(sr),.s_axis_tlast(sl),.m_axis_tdata(md),.m_axis_tvalid(mv),.m_axis_tready(mr),.m_axis_tlast(ml));
  reg [7:0] img[0:783]; reg [7:0] w[0:71]; reg [31:0] b[0:7];
  integer i,k,f,n,fd,gap,nc; reg [31:0] rd;
  task wr(input [31:0] a, input [31:0] d); begin
    @(posedge aclk); awaddr<=a; awvalid<=1; wdata<=d; wvalid<=1; bready<=1;
    @(posedge aclk); while(!(awvalid&&awready)) @(posedge aclk); awvalid<=0;
    while(wvalid && !wready) @(posedge aclk); wvalid<=0;
    while(!bvalid) @(posedge aclk); @(posedge aclk); bready<=0; end endtask
  task rdreg(input [31:0] a); begin
    @(posedge aclk); araddr<=a; arvalid<=1; rready<=1; @(posedge aclk); while(!arready) @(posedge aclk); arvalid<=0;
    while(!rvalid) @(posedge aclk); rd=rdata; @(posedge aclk); rready<=0; end endtask
  always @(posedge aclk) if (dut.cnn_inst.conv_valid) nc=nc+1;
  always @(posedge aclk) if (mv && mr) begin $fwrite(fd,"%0d %0d\n",f,$signed(md)); n=n+1; end
  initial begin
    $readmemh("test_image_0.hex",img); $readmemh("w_all.hex",w); $readmemh("b_all.hex",b);
    gap = 0; if ($test$plusargs("gaps")) gap = 1;
    fd=$fopen(gap ? "out_gaps.txt":"out_multi.txt","w");
    repeat(20) @(posedge aclk); aresetn=1; repeat(10) @(posedge aclk);
    for (f=0; f<8; f=f+1) begin
      for(k=0;k<9;k=k+1) wr(32'h10+4*k, w[f*9+k]);
      wr(32'h34,42883); wr(32'h38,24); wr(32'h40,b[f]);
      n=0; nc=0; wr(32'h00,1); wr(32'h00,0);
      for(i=0;i<784;i=i+1) begin
        if (gap && (i%97==50)) begin sv<=0; @(posedge aclk); @(posedge aclk); end   // a 2-cycle bubble now and then
        sd<={24'd0,img[i]}; sv<=1; sl<=(i==783);
        @(posedge aclk); while(!sr) @(posedge aclk);
      end
      sv<=0; sl<=0; repeat(400) @(posedge aclk);
      rdreg(32'h3C); $display("pass %0d: conv outputs=%0d  pooled=%0d  CYCLES=%0d", f, nc, n, rd);
    end
    $fclose(fd); $finish;
  end
endmodule
