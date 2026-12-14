`timescale 1ns / 1ps

module v2_cnn_top #(
    parameter IMG_WIDTH  = 28,
    parameter DATA_WIDTH = 8
)(
    input  wire        aclk,
    input  wire        aresetn,

    // AXI-Lite Slave
    input  wire [31:0] s_axi_lite_awaddr,
    input  wire        s_axi_lite_awvalid,
    output reg         s_axi_lite_awready,
    input  wire [31:0] s_axi_lite_wdata,
    input  wire [3:0]  s_axi_lite_wstrb,
    input  wire        s_axi_lite_wvalid,
    output reg         s_axi_lite_wready,
    output wire [1:0]  s_axi_lite_bresp,
    output reg         s_axi_lite_bvalid,
    input  wire        s_axi_lite_bready,
    input  wire [31:0] s_axi_lite_araddr,
    input  wire        s_axi_lite_arvalid,
    output reg         s_axi_lite_arready,
    output reg  [31:0] s_axi_lite_rdata,
    output wire [1:0]  s_axi_lite_rresp,
    output reg         s_axi_lite_rvalid,
    input  wire        s_axi_lite_rready,

    // AXI-Stream Slave (pixel in)
    input  wire [31:0] s_axis_tdata,
    input  wire        s_axis_tvalid,
    output wire        s_axis_tready,
    input  wire        s_axis_tlast,

    // AXI-Stream Master (result out)
    output wire [31:0] m_axis_tdata,
    output wire        m_axis_tvalid,
    input  wire        m_axis_tready,
    output wire        m_axis_tlast
);

    assign s_axi_lite_bresp = 2'b00;
    assign s_axi_lite_rresp = 2'b00;

    // Registers
    reg [31:0] ctrl_reg;
    reg [31:0] status_reg;
    reg [7:0]  weight_reg [0:8];

    // INT8 requantization parameters
    reg signed [31:0] m_int_reg;
    reg        [5:0]  shift_reg;
    reg signed [31:0] bias_reg;

    // Cycle counter
    reg [31:0] cycle_count;
    reg [31:0] cycle_count_latched;
    reg        counting;

    wire start_pulse;
    reg  start_prev;

    always @(posedge aclk) begin
        if (!aresetn)
            start_prev <= 0;
        else
            start_prev <= ctrl_reg[0];
    end
    assign start_pulse = ctrl_reg[0] && !start_prev;

    // AXI-Lite Write
    reg [31:0] write_addr_latched;
    reg        aw_done, w_done;

    always @(posedge aclk) begin
        if (!aresetn) begin
            s_axi_lite_awready <= 0;
            s_axi_lite_wready  <= 0;
            s_axi_lite_bvalid  <= 0;
            aw_done <= 0;
            w_done  <= 0;
            write_addr_latched <= 0;
            ctrl_reg <= 0;
            weight_reg[0] <= 0; weight_reg[1] <= 0; weight_reg[2] <= 0;
            weight_reg[3] <= 0; weight_reg[4] <= 0; weight_reg[5] <= 0;
            weight_reg[6] <= 0; weight_reg[7] <= 0; weight_reg[8] <= 0;
            m_int_reg <= 32'd1;
            shift_reg <= 6'd0;
            bias_reg  <= 32'd0;
        end else begin
            s_axi_lite_awready <= 0;
            s_axi_lite_wready  <= 0;

            if (s_axi_lite_awvalid && !aw_done) begin
                s_axi_lite_awready <= 1;
                write_addr_latched <= s_axi_lite_awaddr;
                aw_done <= 1;
            end

            if (s_axi_lite_wvalid && !w_done) begin
                s_axi_lite_wready <= 1;
                w_done <= 1;
            end

            if (aw_done && w_done && !s_axi_lite_bvalid) begin
                s_axi_lite_bvalid <= 1;

                case (write_addr_latched[7:0])
                    8'h00: ctrl_reg       <= s_axi_lite_wdata;
                    8'h10: weight_reg[0]  <= s_axi_lite_wdata[7:0];
                    8'h14: weight_reg[1]  <= s_axi_lite_wdata[7:0];
                    8'h18: weight_reg[2]  <= s_axi_lite_wdata[7:0];
                    8'h1C: weight_reg[3]  <= s_axi_lite_wdata[7:0];
                    8'h20: weight_reg[4]  <= s_axi_lite_wdata[7:0];
                    8'h24: weight_reg[5]  <= s_axi_lite_wdata[7:0];
                    8'h28: weight_reg[6]  <= s_axi_lite_wdata[7:0];
                    8'h2C: weight_reg[7]  <= s_axi_lite_wdata[7:0];
                    8'h30: weight_reg[8]  <= s_axi_lite_wdata[7:0];
                    8'h34: m_int_reg      <= s_axi_lite_wdata;
                    8'h38: shift_reg      <= s_axi_lite_wdata[5:0];
                    8'h40: bias_reg       <= s_axi_lite_wdata;
                endcase
            end

            if (s_axi_lite_bvalid && s_axi_lite_bready) begin
                s_axi_lite_bvalid <= 0;
                aw_done <= 0;
                w_done  <= 0;
            end
        end
    end

    // AXI-Lite Read
    always @(posedge aclk) begin
        if (!aresetn) begin
            s_axi_lite_arready <= 0;
            s_axi_lite_rvalid  <= 0;
            s_axi_lite_rdata   <= 0;
        end else begin
            s_axi_lite_arready <= 0;

            if (s_axi_lite_arvalid && !s_axi_lite_rvalid) begin
                s_axi_lite_arready <= 1;
                s_axi_lite_rvalid  <= 1;

                case (s_axi_lite_araddr[7:0])
                    8'h00: s_axi_lite_rdata <= ctrl_reg;
                    8'h04: s_axi_lite_rdata <= status_reg;
                    8'h10: s_axi_lite_rdata <= {24'd0, weight_reg[0]};
                    8'h14: s_axi_lite_rdata <= {24'd0, weight_reg[1]};
                    8'h18: s_axi_lite_rdata <= {24'd0, weight_reg[2]};
                    8'h1C: s_axi_lite_rdata <= {24'd0, weight_reg[3]};
                    8'h20: s_axi_lite_rdata <= {24'd0, weight_reg[4]};
                    8'h24: s_axi_lite_rdata <= {24'd0, weight_reg[5]};
                    8'h28: s_axi_lite_rdata <= {24'd0, weight_reg[6]};
                    8'h2C: s_axi_lite_rdata <= {24'd0, weight_reg[7]};
                    8'h30: s_axi_lite_rdata <= {24'd0, weight_reg[8]};
                    8'h34: s_axi_lite_rdata <= m_int_reg;
                    8'h38: s_axi_lite_rdata <= {26'd0, shift_reg};
                    8'h3C: s_axi_lite_rdata <= cycle_count_latched;
                    8'h40: s_axi_lite_rdata <= bias_reg;
                    default: s_axi_lite_rdata <= 32'hDEADBEEF;
                endcase
            end

            if (s_axi_lite_rvalid && s_axi_lite_rready)
                s_axi_lite_rvalid <= 0;
        end
    end

    // CNN Core
    wire [19:0] cnn_data_out;
    wire        cnn_valid_out;
    wire        cnn_valid_in;
    wire [7:0]  cnn_pixel_in;

    reg running;
    always @(posedge aclk) begin
        if (!aresetn)
            running <= 0;
        else if (start_pulse)
            running <= 1;
        else if (s_axis_tvalid && s_axis_tready && s_axis_tlast)
            running <= 0;
    end

    assign s_axis_tready = running;
    assign cnn_valid_in  = s_axis_tvalid && s_axis_tready;
    assign cnn_pixel_in  = s_axis_tdata[7:0];

    v2_cnn_core #(
        .IMG_WIDTH(IMG_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) cnn_inst (
        .clk(aclk),
        .rst_n(aresetn),
        .clear(start_pulse),
        .valid_in(cnn_valid_in),
        .pixel_in(cnn_pixel_in),
        .weight0(weight_reg[0]), .weight1(weight_reg[1]), .weight2(weight_reg[2]),
        .weight3(weight_reg[3]), .weight4(weight_reg[4]), .weight5(weight_reg[5]),
        .weight6(weight_reg[6]), .weight7(weight_reg[7]), .weight8(weight_reg[8]),
        .bias_in(bias_reg),
        .m_int(m_int_reg),
        .shift(shift_reg),
        .data_out(cnn_data_out),
        .valid_out(cnn_valid_out)
    );

    // AXI-Stream Master Output
    reg [31:0] out_data_reg;
    reg        out_valid_reg;
    reg        out_last_reg;
    reg [15:0] out_count;

    localparam CONV_OUT_W = IMG_WIDTH - 2;
    localparam POOL_OUT_W = CONV_OUT_W / 2;
    localparam POOL_OUT_H = CONV_OUT_W / 2;
    localparam TOTAL_OUTPUTS = POOL_OUT_W * POOL_OUT_H;

    assign m_axis_tdata  = out_data_reg;
    assign m_axis_tvalid = out_valid_reg;
    assign m_axis_tlast  = out_last_reg;

    always @(posedge aclk) begin
        if (!aresetn) begin
            out_data_reg  <= 0;
            out_valid_reg <= 0;
            out_last_reg  <= 0;
            out_count     <= 0;
            status_reg    <= 0;
        end else begin
            if (out_valid_reg && m_axis_tready) begin
                out_valid_reg <= 0;
                out_last_reg  <= 0;
            end

            if (cnn_valid_out && (!out_valid_reg || m_axis_tready)) begin
                out_data_reg  <= {{12{cnn_data_out[19]}}, cnn_data_out};
                out_valid_reg <= 1;
                out_count     <= out_count + 1;

                if (out_count + 1 >= TOTAL_OUTPUTS) begin
                    out_last_reg <= 1;
                    status_reg   <= 32'd1;
                end
            end

            if (start_pulse) begin
                out_count    <= 0;
                status_reg   <= 0;
                out_last_reg <= 0;
            end
        end
    end

    // Cycle counter
    always @(posedge aclk) begin
        if (!aresetn) begin
            cycle_count         <= 0;
            cycle_count_latched <= 0;
            counting            <= 0;
        end else begin
            if (start_pulse) begin
                cycle_count <= 0;
                counting    <= 1;
            end else if (counting) begin
                cycle_count <= cycle_count + 1;
                if (out_valid_reg && m_axis_tready && out_last_reg) begin
                    cycle_count_latched <= cycle_count + 1;
                    counting            <= 0;
                end
            end
        end
    end

endmodule