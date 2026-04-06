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
    output reg  signed [19:0]      conv_out,
    output reg                     valid_out
);

    localparam TOTAL = 3 * IMG_WIDTH;
    reg [DATA_WIDTH-1:0] sreg [0:TOTAL-1];
    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < TOTAL; i = i + 1)
                sreg[i] <= 0;
        end else if (valid_in) begin
            for (i = TOTAL-1; i > 0; i = i - 1)
                sreg[i] <= sreg[i-1];
            sreg[0] <= pixel_in;
        end
    end

    wire [DATA_WIDTH-1:0] win0, win1, win2;
    wire [DATA_WIDTH-1:0] win3, win4, win5;
    wire [DATA_WIDTH-1:0] win6, win7, win8;

    assign win0 = sreg[2*IMG_WIDTH + 2];
    assign win1 = sreg[2*IMG_WIDTH + 1];
    assign win2 = sreg[2*IMG_WIDTH];
    assign win3 = sreg[IMG_WIDTH + 2];
    assign win4 = sreg[IMG_WIDTH + 1];
    assign win5 = sreg[IMG_WIDTH];
    assign win6 = sreg[2];
    assign win7 = sreg[1];
    assign win8 = sreg[0];

    wire signed [16:0] prod0, prod1, prod2;
    wire signed [16:0] prod3, prod4, prod5;
    wire signed [16:0] prod6, prod7, prod8;

    assign prod0 = $signed({1'b0, win0}) * $signed(weight0);
    assign prod1 = $signed({1'b0, win1}) * $signed(weight1);
    assign prod2 = $signed({1'b0, win2}) * $signed(weight2);
    assign prod3 = $signed({1'b0, win3}) * $signed(weight3);
    assign prod4 = $signed({1'b0, win4}) * $signed(weight4);
    assign prod5 = $signed({1'b0, win5}) * $signed(weight5);
    assign prod6 = $signed({1'b0, win6}) * $signed(weight6);
    assign prod7 = $signed({1'b0, win7}) * $signed(weight7);
    assign prod8 = $signed({1'b0, win8}) * $signed(weight8);

    wire signed [19:0] sum;
    assign sum = prod0 + prod1 + prod2 +
                 prod3 + prod4 + prod5 +
                 prod6 + prod7 + prod8;

    reg [15:0] pixel_count;
    localparam VALID_THRESHOLD = 2 * IMG_WIDTH + 2;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pixel_count <= 0;
        end else if (valid_in) begin
            pixel_count <= pixel_count + 1;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            conv_out  <= 0;
            valid_out <= 0;
        end else begin
            conv_out  <= sum;
            valid_out <= valid_in && (pixel_count >= VALID_THRESHOLD);
        end
    end

endmodule
