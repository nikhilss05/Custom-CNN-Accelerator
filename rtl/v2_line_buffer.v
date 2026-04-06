`timescale 1ns / 1ps

module v2_line_buffer #(
    parameter IMG_WIDTH = 28,
    parameter DATA_WIDTH = 8
)(
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire                    valid_in,
    input  wire [DATA_WIDTH-1:0]   pixel_in,
    output wire [DATA_WIDTH-1:0]   row0_out,
    output wire [DATA_WIDTH-1:0]   row1_out,
    output wire [DATA_WIDTH-1:0]   row2_out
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

    assign row2_out = sreg[0];
    assign row1_out = sreg[IMG_WIDTH];
    assign row0_out = sreg[2*IMG_WIDTH];

endmodule
