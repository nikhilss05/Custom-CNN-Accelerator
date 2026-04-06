`timescale 1ns / 1ps

module v2_pooling #(
    parameter OUT_WIDTH = 26
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        valid_in,
    input  wire [19:0] data_in,
    output reg  [19:0] data_out,
    output reg         valid_out
);

    reg [19:0] line_buf [0:OUT_WIDTH-1];
    reg [19:0] prev_pixel;
    reg [15:0] col_count;
    reg [15:0] row_count;
    
    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < OUT_WIDTH; i = i + 1)
                line_buf[i] <= 0;
            prev_pixel <= 0;
            col_count  <= 0;
            row_count  <= 0;
            data_out   <= 0;
            valid_out  <= 0;
        end else if (valid_in) begin
            valid_out <= 0;

            line_buf[col_count] <= data_in;

            if (row_count[0] == 1 && col_count[0] == 1) begin
                data_out <= data_in;
                valid_out <= 1;
                
                if (prev_pixel > data_in)
                    data_out <= prev_pixel;
                if (line_buf[col_count-1] > data_in && line_buf[col_count-1] > prev_pixel)
                    data_out <= line_buf[col_count-1];
                if (line_buf[col_count] > data_in && line_buf[col_count] > prev_pixel && line_buf[col_count] > line_buf[col_count-1])
                    data_out <= line_buf[col_count];
            end

            prev_pixel <= data_in;

            if (col_count == OUT_WIDTH - 1) begin
                col_count <= 0;
                row_count <= row_count + 1;
            end else begin
                col_count <= col_count + 1;
            end
        end else begin
            valid_out <= 0;
        end
    end

endmodule
