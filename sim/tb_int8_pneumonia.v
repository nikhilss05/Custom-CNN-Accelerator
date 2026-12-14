`timescale 1ns / 1ps

module tb_int8_pneumonia;

    reg aclk = 0;
    reg aresetn = 0;
    always #5 aclk = ~aclk;

    reg  [31:0] s_axi_lite_awaddr  = 0;
    reg         s_axi_lite_awvalid = 0;
    wire        s_axi_lite_awready;
    reg  [31:0] s_axi_lite_wdata   = 0;
    reg  [3:0]  s_axi_lite_wstrb   = 0;
    reg         s_axi_lite_wvalid  = 0;
    wire        s_axi_lite_wready;
    wire [1:0]  s_axi_lite_bresp;
    wire        s_axi_lite_bvalid;
    reg         s_axi_lite_bready  = 0;
    reg  [31:0] s_axi_lite_araddr  = 0;
    reg         s_axi_lite_arvalid = 0;
    wire        s_axi_lite_arready;
    wire [31:0] s_axi_lite_rdata;
    wire [1:0]  s_axi_lite_rresp;
    wire        s_axi_lite_rvalid;
    reg         s_axi_lite_rready  = 0;

    reg  [31:0] s_axis_tdata  = 0;
    reg         s_axis_tvalid = 0;
    wire        s_axis_tready;
    reg         s_axis_tlast  = 0;

    wire [31:0] m_axis_tdata;
    wire        m_axis_tvalid;
    reg         m_axis_tready = 1;
    wire        m_axis_tlast;

    v2_cnn_top #(.IMG_WIDTH(28), .DATA_WIDTH(8)) dut (
        .aclk(aclk), .aresetn(aresetn),
        .s_axi_lite_awaddr(s_axi_lite_awaddr), .s_axi_lite_awvalid(s_axi_lite_awvalid), .s_axi_lite_awready(s_axi_lite_awready),
        .s_axi_lite_wdata(s_axi_lite_wdata), .s_axi_lite_wstrb(s_axi_lite_wstrb), .s_axi_lite_wvalid(s_axi_lite_wvalid), .s_axi_lite_wready(s_axi_lite_wready),
        .s_axi_lite_bresp(s_axi_lite_bresp), .s_axi_lite_bvalid(s_axi_lite_bvalid), .s_axi_lite_bready(s_axi_lite_bready),
        .s_axi_lite_araddr(s_axi_lite_araddr), .s_axi_lite_arvalid(s_axi_lite_arvalid), .s_axi_lite_arready(s_axi_lite_arready),
        .s_axi_lite_rdata(s_axi_lite_rdata), .s_axi_lite_rresp(s_axi_lite_rresp), .s_axi_lite_rvalid(s_axi_lite_rvalid), .s_axi_lite_rready(s_axi_lite_rready),
        .s_axis_tdata(s_axis_tdata), .s_axis_tvalid(s_axis_tvalid), .s_axis_tready(s_axis_tready), .s_axis_tlast(s_axis_tlast),
        .m_axis_tdata(m_axis_tdata), .m_axis_tvalid(m_axis_tvalid), .m_axis_tready(m_axis_tready), .m_axis_tlast(m_axis_tlast)
    );

    reg [7:0]  test_image [0:783];
    reg [31:0] golden     [0:168];
    reg [31:0] captured   [0:168];
    integer cap_idx = 0;
    integer i, mismatches, captured_sum;

    task axi_write(input [31:0] addr, input [31:0] data);
        begin
            @(posedge aclk);
            s_axi_lite_awaddr  <= addr;
            s_axi_lite_awvalid <= 1;
            s_axi_lite_wdata   <= data;
            s_axi_lite_wstrb   <= 4'hF;
            s_axi_lite_wvalid  <= 1;
            s_axi_lite_bready  <= 1;
            wait (s_axi_lite_awready == 1);
            @(posedge aclk);
            s_axi_lite_awvalid <= 0;
            wait (s_axi_lite_wready == 1);
            @(posedge aclk);
            s_axi_lite_wvalid  <= 0;
            wait (s_axi_lite_bvalid == 1);
            @(posedge aclk);
            s_axi_lite_bready  <= 0;
            @(posedge aclk);
        end
    endtask
    
    integer conv_seen = 0;
        integer req_seen  = 0;
        always @(posedge aclk) begin
            if (aresetn) begin
                if (dut.cnn_inst.conv_valid && conv_seen < 28) begin
                    $display("[%0t] CONV[%0d] = %0d  (expected 11619, 6604, 5407, ...)",
                             $time, conv_seen, $signed(dut.cnn_inst.conv_result));
                    conv_seen <= conv_seen + 1;
                end
                if (dut.cnn_inst.requant_valid && req_seen < 30) begin
                    $display("[%0t] REQUANT[%0d] = %0d  (expected 29, 16, 13, 13, 7)",
                             $time, req_seen, dut.cnn_inst.requant_result);
                    req_seen <= req_seen + 1;
                end
            end
        end
    // Pool diagnostic
            reg [31:0] pool_in_seen = 0;
            reg [31:0] pool_out_seen = 0;
            always @(posedge aclk) begin
                if (aresetn) begin
                    if (dut.cnn_inst.requant_valid)
                        pool_in_seen <= pool_in_seen + 1;
                    if (dut.cnn_inst.pool_inst.valid_out)
                        pool_out_seen <= pool_out_seen + 1;
                end
            end
    // Capture outputs
    always @(posedge aclk) begin
        if (aresetn && m_axis_tvalid && m_axis_tready) begin
            if (cap_idx < 169) begin
                captured[cap_idx] <= m_axis_tdata;
                cap_idx           <= cap_idx + 1;
            end
        end
    end

    initial begin
        $readmemh("test_image_0.hex", test_image);
        $readmemh("golden_pool_image0_filter0.hex", golden);

        // Hold reset longer
        aresetn = 0;
        repeat (20) @(posedge aclk);
        aresetn = 1;
        repeat (10) @(posedge aclk);

        $display("[%0t] Reset done. Programming registers...", $time);

        // Program all registers
        axi_write(32'h10, 32'h00000060);
        axi_write(32'h14, 32'h000000E8);
        axi_write(32'h18, 32'h000000B6);
        axi_write(32'h1C, 32'h000000F6);
        axi_write(32'h20, 32'h00000010);
        axi_write(32'h24, 32'h000000AD);
        axi_write(32'h28, 32'h00000040);
        axi_write(32'h2C, 32'h000000F8);
        axi_write(32'h30, 32'h000000A8);
        axi_write(32'h34, 32'd42883);
        axi_write(32'h38, 32'd24);
        axi_write(32'h40, 32'd12015);

        repeat (5) @(posedge aclk);
        
        // ===== DIAGNOSTIC: print everything before streaming =====
        $display("\n========== PRE-STREAM DIAGNOSTIC ==========");
        $display("dut.weight_reg[0..8] = %h %h %h %h %h %h %h %h %h",
                 dut.weight_reg[0], dut.weight_reg[1], dut.weight_reg[2],
                 dut.weight_reg[3], dut.weight_reg[4], dut.weight_reg[5],
                 dut.weight_reg[6], dut.weight_reg[7], dut.weight_reg[8]);
        $display("dut.m_int_reg = %0d (h=%h)", dut.m_int_reg, dut.m_int_reg);
        $display("dut.shift_reg = %0d", dut.shift_reg);
        $display("dut.bias_reg  = %0d (h=%h)", dut.bias_reg, dut.bias_reg);
        $display("conv_inst.bias_in = %0d (h=%h)", $signed(dut.cnn_inst.conv_inst.bias_in), dut.cnn_inst.conv_inst.bias_in);
        $display("conv_inst.weight0 = %h", dut.cnn_inst.conv_inst.weight0);
        $display("conv_inst.weight4 = %h", dut.cnn_inst.conv_inst.weight4);
        $display("requant_inst.m_int = %0d (h=%h)", dut.cnn_inst.requant_inst.m_int, dut.cnn_inst.requant_inst.m_int);
        $display("requant_inst.shift = %0d", dut.cnn_inst.requant_inst.shift);
        $display("==========================================\n");

        $display("[%0t] Issuing START pulse...", $time);
        axi_write(32'h00, 32'h00000001);

        repeat (10) @(posedge aclk);
        while (s_axis_tready !== 1'b1) @(posedge aclk);

        $display("[%0t] Streaming 784 pixels...", $time);

        for (i = 0; i < 784; i = i + 1) begin
            s_axis_tdata  <= {24'd0, test_image[i]};
            s_axis_tvalid <= 1'b1;
            s_axis_tlast  <= (i == 783) ? 1'b1 : 1'b0;
            @(posedge aclk);
            while (s_axis_tready !== 1'b1) @(posedge aclk);
        end
        s_axis_tvalid <= 1'b0;
        s_axis_tlast  <= 1'b0;

        $display("[%0t] Streaming done. Waiting for 169 outputs...", $time);

        wait (cap_idx == 169);
        repeat (10) @(posedge aclk);

        mismatches   = 0;
        captured_sum = 0;
        $display("\n========== RESULTS ==========");
        for (i = 0; i < 169; i = i + 1) begin
            captured_sum = captured_sum + captured[i];
            if (captured[i] !== golden[i]) begin
                mismatches = mismatches + 1;
                if (mismatches <= 8)
                    $display("  MISMATCH idx=%0d  got=%0d  expected=%0d",
                             i, captured[i], golden[i]);
            end
        end

        $display("First 13 captured: %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d",
                 captured[0], captured[1], captured[2], captured[3], captured[4], captured[5],
                 captured[6], captured[7], captured[8], captured[9], captured[10], captured[11], captured[12]);
        $display("Expected:          29 13 7 6 10 9 12 15 27 22 22 22 27");
        $display("Captured sum: %0d   (expected 2341)", captured_sum);
        $display("Mismatches:   %0d / 169", mismatches);

        if (mismatches == 0 && captured_sum == 2341)
            $display(">>> TEST PASSED <<<");
        else
            $display(">>> TEST FAILED <<<");

        $finish;
    end

    initial begin
        #5_000_000;
        $display("[%0t] TIMEOUT", $time);
        $display("cap_idx reached %0d / 169", cap_idx);
        $display("pool_in_seen  = %0d (expected 676)", pool_in_seen);
        $display("pool_out_seen = %0d (expected 169)", pool_out_seen);
        $display("pool_inst.in_count  = %0d", dut.cnn_inst.pool_inst.in_count);
        $display("pool_inst.out_count = %0d", dut.cnn_inst.pool_inst.out_count);
        $display("pool_inst.emitting  = %b", dut.cnn_inst.pool_inst.emitting);
        $finish;
    end

endmodule