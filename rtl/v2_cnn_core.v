`timescale 1ns / 1ps
module v2_cnn_core #(
    parameter IMG_WIDTH = 28,
    parameter DATA_WIDTH = 8
)(
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire                    clear,
    input  wire                    valid_in,
    input  wire [DATA_WIDTH-1:0]   pixel_in,
    input  wire [DATA_WIDTH-1:0]   weight0, weight1, weight2,
    input  wire [DATA_WIDTH-1:0]   weight3, weight4, weight5,
    input  wire [DATA_WIDTH-1:0]   weight6, weight7, weight8,
    input  wire signed [31:0]      bias_in,
    input  wire signed [31:0]      m_int,
    input  wire        [5:0]       shift,
    output wire [19:0]             data_out,
    output wire                    valid_out
);
    wire signed [19:0] conv_result;
    wire               conv_valid;
    wire        [7:0]  requant_result;
    wire               requant_valid;

    v2_conv2d #(
        .IMG_WIDTH(IMG_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) conv_inst (
        .clk(clk), .rst_n(rst_n), .clear(clear),
        .valid_in(valid_in),
        .pixel_in(pixel_in),
        .weight0(weight0), .weight1(weight1), .weight2(weight2),
        .weight3(weight3), .weight4(weight4), .weight5(weight5),
        .weight6(weight6), .weight7(weight7), .weight8(weight8),
        .bias_in(bias_in),
        .conv_out(conv_result),
        .valid_out(conv_valid)
    );

    v2_requant requant_inst (
        .clk(clk), .rst_n(rst_n),
        .valid_in(conv_valid),
        .acc_in(conv_result),
        .m_int(m_int),
        .shift(shift),
        .act_out(requant_result),
        .valid_out(requant_valid)
    );

    v2_pooling #(
        .OUT_WIDTH(IMG_WIDTH - 2)
    ) pool_inst (
        .clk(clk), .rst_n(rst_n), .clear(clear),
        .valid_in(requant_valid),
        .data_in({12'd0, requant_result}),
        .data_out(data_out),
        .valid_out(valid_out)
    );
endmodule
