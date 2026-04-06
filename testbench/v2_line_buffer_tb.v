`timescale 1ns / 1ps

module v2_line_buffer_tb;

    reg        clk, rst_n, valid_in;
    reg  [7:0] pixel_in;
    wire [7:0] row0_out, row1_out, row2_out;

    v2_line_buffer #(.IMG_WIDTH(4), .DATA_WIDTH(8)) uut (
        .clk(clk), .rst_n(rst_n), .valid_in(valid_in),
        .pixel_in(pixel_in), .row0_out(row0_out), .row1_out(row1_out), .row2_out(row2_out)
    );

    always #5 clk = ~clk;
    integer k;

    initial begin
        clk = 0; rst_n = 0; valid_in = 0; pixel_in = 0;
        #20; rst_n = 1; #10;

        valid_in = 1;
        for (k = 1; k <= 12; k = k + 1) begin
            pixel_in = k; #10;
        end
        valid_in = 0; #10;

        $display("After 3 rows: row0=%0d(exp 4) row1=%0d(exp 8) row2=%0d(exp 12)",
                 row0_out, row1_out, row2_out);

        valid_in = 1; pixel_in = 13; #10; valid_in = 0; #10;
        $display("After +1 pixel: row0=%0d(exp 5) row1=%0d(exp 9) row2=%0d(exp 13)",
                 row0_out, row1_out, row2_out);

        $display("=== LINE BUFFER TESTS DONE ===");
        $finish;
    end
endmodule
