`timescale 1ns / 1ps
//-----------------------------------------------------------------------------
// v2_pooling.v - 2x2 max pool, pipelined for timing closure
// Stores 676 conv outputs, emits 169 max-pool outputs.
// Pipeline:
//   Stage 1: compute base_idx
//   Stage 2: read 4 values from memory
//   Stage 3: compute max-of-4, register output
//-----------------------------------------------------------------------------

module v2_pooling #(
    parameter OUT_WIDTH = 26
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        clear,
    input  wire        valid_in,
    input  wire [19:0] data_in,
    output reg  [19:0] data_out,
    output reg         valid_out
);
    localparam IN_PIXELS   = OUT_WIDTH * OUT_WIDTH;
    localparam POOL_W      = OUT_WIDTH / 2;
    localparam POOL_PIXELS = POOL_W * POOL_W;

    (* ram_style = "block" *) reg [19:0] mem [0:IN_PIXELS-1];

    reg [15:0] in_count;
    reg [15:0] out_count;
    reg        emitting;
    integer ii;

    reg        s1_valid;
    reg [15:0] s1_base;

    reg        s2_valid;
    reg [19:0] s2_v0, s2_v1, s2_v2, s2_v3;

    // memory has no reset, written in its own block
    always @(posedge clk)
        if (valid_in && in_count < IN_PIXELS) mem[in_count] <= data_in;

    wire [19:0] max_01 = (s2_v0 > s2_v1) ? s2_v0 : s2_v1;
    wire [19:0] max_23 = (s2_v2 > s2_v3) ? s2_v2 : s2_v3;
    wire [19:0] max_all = (max_01 > max_23) ? max_01 : max_23;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_count  <= 0;
            out_count <= 0;
            emitting  <= 0;
            s1_valid  <= 0;
            s1_base   <= 0;
            s2_valid  <= 0;
            s2_v0 <= 0; s2_v1 <= 0; s2_v2 <= 0; s2_v3 <= 0;
            data_out  <= 0;
            valid_out <= 0;
        end else if (clear) begin
            in_count <= 0; out_count <= 0; emitting <= 0;
            s1_valid <= 0; s2_valid <= 0; valid_out <= 0;
        end else begin
            if (valid_in && in_count < IN_PIXELS) begin
                in_count <= in_count + 1;
                if (in_count + 1 == IN_PIXELS) begin
                    emitting  <= 1;
                    out_count <= 0;
                end
            end

            s1_valid <= 0;
            if (emitting && out_count < POOL_PIXELS) begin
                s1_base  <= (out_count / POOL_W) * (2 * OUT_WIDTH)
                          + (out_count % POOL_W) * 2;
                s1_valid <= 1;
                out_count <= out_count + 1;
                if (out_count + 1 == POOL_PIXELS) begin
                    emitting <= 0;
                    in_count <= 0;
                end
            end

            s2_valid <= s1_valid;
            if (s1_valid) begin
                s2_v0 <= mem[s1_base];
                s2_v1 <= mem[s1_base + 1];
                s2_v2 <= mem[s1_base + OUT_WIDTH];
                s2_v3 <= mem[s1_base + OUT_WIDTH + 1];
            end

            valid_out <= s2_valid;
            if (s2_valid) begin
                data_out <= max_all;
            end
        end
    end

endmodule



