`timescale 1ns / 1ps

module v2_conv2d_tb;

    reg         clk, rst_n, valid_in;
    reg  [7:0]  pixel_in;
    reg  [7:0]  w0, w1, w2, w3, w4, w5, w6, w7, w8;
    wire signed [19:0] conv_out;
    wire        valid_out;

    v2_conv2d #(.IMG_WIDTH(4), .DATA_WIDTH(8)) uut (
        .clk(clk), .rst_n(rst_n), .valid_in(valid_in), .pixel_in(pixel_in),
        .weight0(w0), .weight1(w1), .weight2(w2),
        .weight3(w3), .weight4(w4), .weight5(w5),
        .weight6(w6), .weight7(w7), .weight8(w8),
        .conv_out(conv_out), .valid_out(valid_out)
    );

    always #5 clk = ~clk;
    reg [7:0] image [0:15];
    integer k;

    initial begin
        clk = 0; rst_n = 0; valid_in = 0; pixel_in = 0;
        w0 = 1; w1 = 1; w2 = 1; w3 = 1; w4 = 1; w5 = 1; w6 = 1; w7 = 1; w8 = 1;
        for (k = 0; k < 16; k = k + 1) image[k] = k + 1;
        #20; rst_n = 1; #10;

        valid_in = 1;
        for (k = 0; k < 16; k = k + 1) begin
            pixel_in = image[k]; #10;
        end
        valid_in = 0; #50;

        $display("=== CONV2D TEST DONE ===");
        $finish;
    end

    always @(posedge clk) begin
        if (valid_out) $display("  conv_out = %0d at time %0t", $signed(conv_out), $time);
    end
endmodule
