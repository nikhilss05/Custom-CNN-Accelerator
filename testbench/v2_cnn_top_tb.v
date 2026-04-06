`timescale 1ns / 1ps

module v2_cnn_top_tb;

    reg         aclk, aresetn;
    reg  [31:0] awaddr, wdata, araddr;
    reg         awvalid, wvalid, bready, arvalid, rready;
    reg  [3:0]  wstrb;
    wire        awready, wready, bvalid, arready, rvalid;
    wire [31:0] rdata;
    wire [1:0]  bresp, rresp;
    reg  [31:0] s_tdata;
    reg         s_tvalid, s_tlast;
    wire        s_tready;
    wire [31:0] m_tdata;
    wire        m_tvalid, m_tlast;
    reg         m_tready;

    v2_cnn_top #(.IMG_WIDTH(6), .DATA_WIDTH(8)) uut (
        .aclk(aclk), .aresetn(aresetn),
        .s_axi_lite_awaddr(awaddr), .s_axi_lite_awvalid(awvalid), .s_axi_lite_awready(awready),
        .s_axi_lite_wdata(wdata), .s_axi_lite_wstrb(wstrb), .s_axi_lite_wvalid(wvalid), .s_axi_lite_wready(wready),
        .s_axi_lite_bresp(bresp), .s_axi_lite_bvalid(bvalid), .s_axi_lite_bready(bready),
        .s_axi_lite_araddr(araddr), .s_axi_lite_arvalid(arvalid), .s_axi_lite_arready(arready),
        .s_axi_lite_rdata(rdata), .s_axi_lite_rresp(rresp), .s_axi_lite_rvalid(rvalid), .s_axi_lite_rready(rready),
        .s_axis_tdata(s_tdata), .s_axis_tvalid(s_tvalid), .s_axis_tready(s_tready), .s_axis_tlast(s_tlast),
        .m_axis_tdata(m_tdata), .m_axis_tvalid(m_tvalid), .m_axis_tready(m_tready), .m_axis_tlast(m_tlast)
    );

    always #5 aclk = ~aclk;

    task axi_write(input [31:0] addr, input [31:0] data);
        begin
            @(posedge aclk);
            awaddr = addr; awvalid = 1; wdata = data; wstrb = 4'hF; wvalid = 1; bready = 1;
            @(posedge aclk); while (!awready) @(posedge aclk); awvalid = 0;
            while (!wready) @(posedge aclk); wvalid = 0;
            while (!bvalid) @(posedge aclk); @(posedge aclk); bready = 0;
        end
    endtask

    task axi_read(input [31:0] addr);
        begin
            @(posedge aclk); araddr = addr; arvalid = 1; rready = 1;
            wait(arready); @(posedge aclk); arvalid = 0;
            wait(rvalid); $display("  Read 0x%02h = %0d", addr[7:0], rdata);
            @(posedge aclk); rready = 0;
        end
    endtask

    integer k, out_count;

    initial begin
        aclk = 0; aresetn = 0; awaddr = 0; awvalid = 0; wdata = 0; wstrb = 0;
        wvalid = 0; bready = 0; araddr = 0; arvalid = 0; rready = 0;
        s_tdata = 0; s_tvalid = 0; s_tlast = 0; m_tready = 1; out_count = 0;
        #50; aresetn = 1; #20;

        $display("=== Writing weights ===");
        axi_write(32'h10, 1); axi_write(32'h14, 1); axi_write(32'h18, 1);
        axi_write(32'h1C, 1); axi_write(32'h20, 1); axi_write(32'h24, 1);
        axi_write(32'h28, 1); axi_write(32'h2C, 1); axi_write(32'h30, 1);

        $display("=== Starting ===");
        axi_write(32'h00, 1);

        $display("=== Streaming 6x6 image ===");
        for (k = 1; k <= 36; k = k + 1) begin
            @(posedge aclk); s_tdata = k; s_tvalid = 1;
            s_tlast = (k == 36) ? 1 : 0;
            wait(s_tready); @(posedge aclk);
        end
        s_tvalid = 0; s_tlast = 0;
        #2000;

        $display("=== Status ===");
        axi_read(32'h04);
        $display("=== Total outputs: %0d ===", out_count);
        $display("=== CNN TOP TEST DONE ===");
        $finish;
    end

    always @(posedge aclk) begin
        if (m_tvalid && m_tready) begin
            $display("  OUTPUT[%0d] = %0d %s", out_count, $signed(m_tdata), m_tlast ? "(LAST)" : "");
            out_count = out_count + 1;
        end
    end
endmodule
