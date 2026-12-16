// SPDX-License-Identifier: MIT
// Ported from hdl-util/hdmi tmds_channel.sv (Verilog-2001)

module hdmi_tmds_channel #(
    parameter CN = 0
) (
    input  wire       clk_pixel,
    input  wire [7:0] video_data,
    input  wire [3:0] data_island_data,
    input  wire [1:0] control_data,
    input  wire [2:0] mode,
    output reg  [9:0] tmds
);
    localparam [9:0] TMDS_IDLE = 10'b1101010100;

    reg signed [3:0] acc_h;      // signed disparity accumulator / 2
    reg [8:0] q_m;
    reg [8:0] q_m_r;
    reg signed [3:0] d_r;        // (#ones in q_m[7:0]) - 4
    reg [2:0] mode_r;
    reg [3:0] data_island_data_r;
    reg [1:0] control_data_r;
    wire [9:0] video_coding;
    wire [3:0] N1D;
    wire [3:0] N1q_comb;
    wire signed [3:0] d_comb;
    reg signed [3:0] val;
    reg [9:0] q_out;

    integer i;

    reg [9:0] control_coding;
    reg [9:0] terc4_coding;
    wire [9:0] video_guard_band;
    reg [9:0] data_guard_band;

    initial tmds = TMDS_IDLE;
    initial acc_h = 4'sd0;
    initial q_m_r = 9'd0;
    initial d_r = 4'sd0;
    initial mode_r = 3'd0;
    initial data_island_data_r = 4'd0;
    initial control_data_r = 2'd0;

    assign video_coding = q_out;

    assign N1D = video_data[0] + video_data[1] + video_data[2] + video_data[3] +
                 video_data[4] + video_data[5] + video_data[6] + video_data[7];

    assign N1q_comb = q_m[0] + q_m[1] + q_m[2] + q_m[3] +
                      q_m[4] + q_m[5] + q_m[6] + q_m[7];
    assign d_comb = N1q_comb - 4'd4;

    // Stage 1: transition-minimized word and its balanced-disparity term.
    always @(*) begin
        if (N1D > 4'd4 || (N1D == 4'd4 && video_data[0] == 1'b0)) begin
            q_m[0] = video_data[0];
            for (i = 0; i < 7; i = i + 1)
                q_m[i + 1] = q_m[i] ~^ video_data[i + 1];
            q_m[8] = 1'b0;
        end else begin
            q_m[0] = video_data[0];
            for (i = 0; i < 7; i = i + 1)
                q_m[i + 1] = q_m[i] ^ video_data[i + 1];
            q_m[8] = 1'b1;
        end
    end

    always @(posedge clk_pixel) begin
        q_m_r <= q_m;
        d_r <= d_comb;
        mode_r <= mode;
        data_island_data_r <= data_island_data;
        control_data_r <= control_data;
    end

    // Stage 2: DC balance and output coding using registered q_m/d.
    always @(*) begin
        if (acc_h == 4'sd0 || d_r == 4'sd0) begin
            if (q_m_r[8]) begin
                val = d_r;
                q_out = {2'b01, q_m_r[7:0]};
            end else begin
                val = -d_r;
                q_out = {2'b10, ~q_m_r[7:0]};
            end
        end else if ((acc_h > 4'sd0 && d_r > 4'sd0) ||
                     (acc_h < 4'sd0 && d_r < 4'sd0)) begin
            val = -d_r + (q_m_r[8] ? 4'sd1 : 4'sd0);
            q_out = {1'b1, q_m_r[8], ~q_m_r[7:0]};
        end else begin
            val = q_m_r[8] ? d_r : (d_r - 4'sd1);
            q_out = {1'b0, q_m_r[8], q_m_r[7:0]};
        end
    end

    always @(posedge clk_pixel)
        acc_h <= (mode_r != 3'd1) ? 4'sd0 : acc_h + val;

    always @(*) begin
        case (control_data_r)
            2'b00: control_coding = 10'b1101010100;
            2'b01: control_coding = 10'b0010101011;
            2'b10: control_coding = 10'b0101010100;
            default: control_coding = 10'b1010101011;
        endcase
    end

    always @(*) begin
        case (data_island_data_r)
            4'b0000: terc4_coding = 10'b1010011100;
            4'b0001: terc4_coding = 10'b1001100011;
            4'b0010: terc4_coding = 10'b1011100100;
            4'b0011: terc4_coding = 10'b1011100010;
            4'b0100: terc4_coding = 10'b0101110001;
            4'b0101: terc4_coding = 10'b0100011110;
            4'b0110: terc4_coding = 10'b0110001110;
            4'b0111: terc4_coding = 10'b0100111100;
            4'b1000: terc4_coding = 10'b1011001100;
            4'b1001: terc4_coding = 10'b0100111001;
            4'b1010: terc4_coding = 10'b0110011100;
            4'b1011: terc4_coding = 10'b1011000110;
            4'b1100: terc4_coding = 10'b1010001110;
            4'b1101: terc4_coding = 10'b1001110001;
            4'b1110: terc4_coding = 10'b0101100011;
            default: terc4_coding = 10'b1011000011;
        endcase
    end

    generate
        if (CN == 0 || CN == 2)
            assign video_guard_band = 10'b1011001100;
        else
            assign video_guard_band = 10'b0100110011;
    endgenerate

    always @(*) begin
        if (CN == 1 || CN == 2)
            data_guard_band = 10'b0100110011;
        else begin
            case (control_data_r)
                2'b00: data_guard_band = 10'b1010001110;
                2'b01: data_guard_band = 10'b1001110001;
                2'b10: data_guard_band = 10'b0101100011;
                default: data_guard_band = 10'b1011000011;
            endcase
        end
    end

    always @(posedge clk_pixel) begin
        case (mode_r)
            3'd0: tmds <= control_coding;
            3'd1: tmds <= video_coding;
            3'd2: tmds <= video_guard_band;
            3'd3: tmds <= terc4_coding;
            3'd4: tmds <= data_guard_band;
            default: tmds <= TMDS_IDLE;
        endcase
    end
endmodule
