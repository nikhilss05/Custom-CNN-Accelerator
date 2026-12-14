`timescale 1ns / 1ps
module v2_conv2d #(
    parameter IMG_WIDTH = 28,
    parameter DATA_WIDTH = 8
)(
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire                    clear,      // synchronous: start of a new filter pass
    input  wire                    valid_in,
    input  wire [DATA_WIDTH-1:0]   pixel_in,
    input  wire [DATA_WIDTH-1:0]   weight0, weight1, weight2,
    input  wire [DATA_WIDTH-1:0]   weight3, weight4, weight5,
    input  wire [DATA_WIDTH-1:0]   weight6, weight7, weight8,
    input  wire signed [31:0]      bias_in,
    output reg  signed [19:0]      conv_out,
    output reg                     valid_out
);
    localparam TOTAL = 3 * IMG_WIDTH;
    reg [DATA_WIDTH-1:0] sreg [0:TOTAL-1];
    integer i;

    always @(posedge clk) begin
        if (valid_in) begin
            for (i = TOTAL-1; i > 0; i = i - 1) sreg[i] <= sreg[i-1];
            sreg[0] <= pixel_in;
        end
    end

    wire [DATA_WIDTH-1:0] win0 = sreg[2*IMG_WIDTH + 2];
    wire [DATA_WIDTH-1:0] win1 = sreg[2*IMG_WIDTH + 1];
    wire [DATA_WIDTH-1:0] win2 = sreg[2*IMG_WIDTH];
    wire [DATA_WIDTH-1:0] win3 = sreg[IMG_WIDTH + 2];
    wire [DATA_WIDTH-1:0] win4 = sreg[IMG_WIDTH + 1];
    wire [DATA_WIDTH-1:0] win5 = sreg[IMG_WIDTH];
    wire [DATA_WIDTH-1:0] win6 = sreg[2];
    wire [DATA_WIDTH-1:0] win7 = sreg[1];
    wire [DATA_WIDTH-1:0] win8 = sreg[0];

    wire signed [16:0] prod0 = $signed(win0) * $signed(weight0);
    wire signed [16:0] prod1 = $signed(win1) * $signed(weight1);
    wire signed [16:0] prod2 = $signed(win2) * $signed(weight2);
    wire signed [16:0] prod3 = $signed(win3) * $signed(weight3);
    wire signed [16:0] prod4 = $signed(win4) * $signed(weight4);
    wire signed [16:0] prod5 = $signed(win5) * $signed(weight5);
    wire signed [16:0] prod6 = $signed(win6) * $signed(weight6);
    wire signed [16:0] prod7 = $signed(win7) * $signed(weight7);
    wire signed [16:0] prod8 = $signed(win8) * $signed(weight8);

    wire signed [19:0] sum = prod0 + prod1 + prod2 + prod3 + prod4 + prod5 +
                              prod6 + prod7 + prod8 + $signed(bias_in[19:0]);

    // Validity is decided for the pixel being shifted in (pix_count = its index),
    // then the sum is registered one cycle later from the post-shift window.
    // Stream gaps can't duplicate a window, and the last window isn't lost.
    reg  [15:0] pix_count;
    reg  [4:0]  col;            // column of the incoming pixel, wraps at IMG_WIDTH-1
    reg         tap_valid;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pix_count <= 0; col <= 0; tap_valid <= 0;
        end else if (clear) begin
            pix_count <= 0; col <= 0; tap_valid <= 0;
        end else begin
            tap_valid <= valid_in && (pix_count >= 2*IMG_WIDTH + 2) && (col >= 2);
            if (valid_in) begin
                pix_count <= pix_count + 1;
                col       <= (col == IMG_WIDTH-1) ? 5'd0 : col + 1'b1;
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            conv_out  <= 0;
            valid_out <= 0;
        end else if (clear) begin
            valid_out <= 0;
        end else begin
            conv_out  <= sum;
            valid_out <= tap_valid;
        end
    end

endmodule