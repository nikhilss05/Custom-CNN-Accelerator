`timescale 1ns / 1ps
module v2_conv2d #(
    parameter IMG_WIDTH = 28,
    parameter DATA_WIDTH = 8
)(
    input  wire                    clk,
    input  wire                    rst_n,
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

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < TOTAL; i = i + 1) sreg[i] <= 0;
        end else if (valid_in) begin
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

    // Track which input pixel is being received (1..N)
    // After valid_in cycle with pixel N, pix_count = N+1
    reg [15:0] pix_count;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) pix_count <= 0;
        else if (valid_in) pix_count <= pix_count + 1;
    end

    // Output coordinate that THIS cycle's sum corresponds to.
    // First valid window: sum is computed during the cycle where pix_count
    // transitions from 58 to 59 (i.e., pix_count==58 at start of cycle, valid_in high,
    // pixel #58 (zero-indexed) is on pixel_in, BUT the registered sreg still shows
    // 58 pixels. So the sum during that cycle uses sreg=[57,56,...,0] which does NOT
    // include pixel 58. Window is INCOMPLETE.
    //
    // Next cycle (pix_count==59), sreg=[58,57,...,1]. Tap reads pixel 0 at sreg[58],
    // pixel 1 at sreg[57], ..., pixel 58 at sreg[0]. CORRECT first window.
    // valid_out (registered) fires at end of cycle pix_count==59, so we set valid_now
    // when pix_count==59 (i.e., >= 59).
    //
    // The output corresponds to image position (row=2, col=2) for this first window.
    // In general, when pix_count==K, current sum corresponds to bottom-right pixel
    // at position (K-1) (because sreg now contains pixel K-1 at sreg[0]).
    // We want output row = (K-1)/IMG_WIDTH - 2, col = (K-1)%IMG_WIDTH - 2.
    // Valid when row >= 0 AND col >= 0 AND col <= OUT_WIDTH-1.
    //   row >= 0  ?  K-1 >= 2*IMG_WIDTH  ?  K >= 2*IMG_WIDTH + 1
    //   col in [0,25]  ?  (K-1)%IMG_WIDTH in [2, 27]
    //
    // For IMG_WIDTH=28: K>=57 AND (K-1)%28 in [2..27].
    // First valid window is at K=59, where (K-1)%28 = 58%28 = 2. ?
    // Last valid in row 0: K=84, (K-1)%28 = 27. ? (26 outputs for K=59..84)
    // K=85: (K-1)%28 = 0  ? invalid
    // K=86: (K-1)%28 = 1  ? invalid
    // K=87: (K-1)%28 = 2  ? first valid of row 1 ?
    //
    // valid_now is asserted during the cycle when sum is correct; conv_out and
    // valid_out register at end of that cycle.

    wire [15:0] km1 = pix_count - 1;
    wire [15:0] km1_col = km1 % IMG_WIDTH;
    // Hold "active" one cycle past last valid_in to catch the final output
        reg valid_in_d;
        always @(posedge clk or negedge rst_n) begin
            if (!rst_n) valid_in_d <= 0;
            else valid_in_d <= valid_in;
        end
    
        wire valid_now = (valid_in || valid_in_d)
                         && (pix_count >= 2*IMG_WIDTH + 1)
                         && (km1_col >= 2)
                         && (km1_col <= IMG_WIDTH - 1);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            conv_out  <= 0;
            valid_out <= 0;
        end else begin
            conv_out  <= sum;
            valid_out <= valid_now;
        end
    end

endmodule