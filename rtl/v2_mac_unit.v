`timescale 1ns / 1ps

module v2_mac_unit (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        clear,
    input  wire        enable,
    input  wire [7:0]  pixel,
    input  wire [7:0]  weight,
    output reg  [19:0] acc_out
);

    wire signed [16:0] product;

    assign product = $signed({1'b0, pixel}) * $signed(weight);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc_out <= 20'd0;
        end else if (clear) begin
            acc_out <= 20'd0;
        end else if (enable) begin
            acc_out <= $signed(acc_out) + product;
        end
    end

endmodule
