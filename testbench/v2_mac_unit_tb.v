`timescale 1ns / 1ps

module v2_mac_unit_tb;

    reg        clk;
    reg        rst_n;
    reg        clear;
    reg        enable;
    reg  [7:0] pixel;
    reg  [7:0] weight;
    wire [19:0] acc_out;

    v2_mac_unit uut (
        .clk(clk), .rst_n(rst_n), .clear(clear),
        .enable(enable), .pixel(pixel), .weight(weight), .acc_out(acc_out)
    );

    always #5 clk = ~clk;

    initial begin
        clk = 0; rst_n = 0; clear = 0; enable = 0; pixel = 0; weight = 0;
        #20; rst_n = 1; #10;

        // TEST 1: 10 * 3 = 30
        clear = 1; #10; clear = 0;
        pixel = 8'd10; weight = 8'd3; enable = 1; #10; enable = 0; #10;
        $display("TEST 1: pixel=10, weight=3, acc_out = %0d (expected 30)", $signed(acc_out));

        // TEST 2: 30 + (5*4) = 50
        pixel = 8'd5; weight = 8'd4; enable = 1; #10; enable = 0; #10;
        $display("TEST 2: accumulate, acc_out = %0d (expected 50)", $signed(acc_out));

        // TEST 3: negative weight
        clear = 1; #10; clear = 0;
        pixel = 8'd10; weight = 8'hFE; enable = 1; #10; enable = 0; #10;
        $display("TEST 3: pixel=10, weight=-2, acc_out = %0d (expected -20)", $signed(acc_out));

        // TEST 4: clear
        clear = 1; #10; clear = 0; #10;
        $display("TEST 4: after clear, acc_out = %0d (expected 0)", $signed(acc_out));

        // TEST 5: full 3x3
        clear = 1; #10; clear = 0;
        pixel = 8'd1; weight = 8'd1; enable = 1; #10;
        pixel = 8'd2; #10; pixel = 8'd3; #10; pixel = 8'd4; #10;
        pixel = 8'd5; #10; pixel = 8'd6; #10; pixel = 8'd7; #10;
        pixel = 8'd8; #10; pixel = 8'd9; #10;
        enable = 0; #10;
        $display("TEST 5: 3x3 sum, acc_out = %0d (expected 45)", $signed(acc_out));

        $display("=== ALL TESTS DONE ===");
        $finish;
    end
endmodule
