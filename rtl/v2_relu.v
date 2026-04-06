`timescale 1ns / 1ps

module v2_relu (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        valid_in,
    input  wire signed [19:0] data_in,
    output reg  [19:0] data_out,
    output reg         valid_out
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            data_out  <= 0;
            valid_out <= 0;
        end else begin
            valid_out <= valid_in;
            if (data_in[19] == 1'b1)
                data_out <= 20'd0;
            else
                data_out <= data_in;
        end
    end

endmodule
