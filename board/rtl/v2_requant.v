`timescale 1ns / 1ps
//-----------------------------------------------------------------------------
// v2_requant.v
//
// INT8 requantization unit with built-in ReLU.
// Replaces v2_relu.v in the pipeline.
//
// Operation (matches Python golden reference):
//     scaled = (acc_in * M_int) >>> SHIFT       // arithmetic right shift
//     act_out = clamp(scaled, 0, 127)           // ReLU + saturate to int8
//
// Inputs:
//   acc_in  : 20-bit signed conv accumulator output
//   m_int   : requantization multiplier (from AXI-Lite register, int32)
//   shift   : right-shift amount (from AXI-Lite register, typically 24)
//
// Output:
//   act_out : 8-bit unsigned activation in range [0, 127]
//
// Pipeline latency: 2 cycles (multiply, then shift+clamp)
//-----------------------------------------------------------------------------

module v2_requant (
    input  wire                clk,
    input  wire                rst_n,
    input  wire                valid_in,
    input  wire signed [19:0]  acc_in,         // conv accumulator (signed 20-bit)
    input  wire signed [31:0]  m_int,          // requant multiplier (signed 32-bit)
    input  wire        [5:0]   shift,          // right-shift amount (0-63)
    output reg         [7:0]   act_out,        // INT8 activation [0,127]
    output reg                 valid_out
);

    // Stage 1: multiply (signed 20 x signed 32 -> signed 52)
    reg signed [51:0] mul_r;
    reg               v1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mul_r <= 0;
            v1    <= 0;
        end else begin
            mul_r <= acc_in * m_int;
            v1    <= valid_in;
        end
    end

    // Stage 2: arithmetic right shift + ReLU + saturate
    // Uses combinational shift then registers the result
    wire signed [51:0] shifted;
    assign shifted = mul_r >>> shift;          // arithmetic shift, preserves sign

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            act_out   <= 0;
            valid_out <= 0;
        end else begin
            valid_out <= v1;
            if (shifted < 0)
                act_out <= 8'd0;               // ReLU: clamp negatives to 0
            else if (shifted > 127)
                act_out <= 8'd127;             // Saturate to INT8 positive max
            else
                act_out <= shifted[7:0];
        end
    end

endmodule