// SPDX-License-Identifier: MIT
// ECP5 TMDS serializer using ODDRX1F (2 bits per 125 MHz clock)
// Adapted from BrunoLevy/learn-fpga, hdl-util/hdmi, cheyao/icepi-zero vga2dvid

module hdmi_serializer_ecp5 #(
    parameter TMDS_CLOCK_DDR = 0,
    parameter TMDS_DIFFERENTIAL = 0
) (
    input  wire        clk_pixel,
    input  wire        clk_serial,
    input  wire        reset,
    input  wire [9:0]  tmds_internal_0,
    input  wire [9:0]  tmds_internal_1,
    input  wire [9:0]  tmds_internal_2,
    output wire [3:0]  tmds_p,
    output wire [3:0]  tmds_n
);

    wire      tmds_shift_load;

    reg [9:0] tmds_shift_0;
    reg [9:0] tmds_shift_1;
    reg [9:0] tmds_shift_2;
    reg [9:0] shift_clock;

    // Match emard hdmi_interface / xgsoc: load every 5th serial clock, DVI clock char 10'h3e0
    // Per-channel one-hot ring load phase keeps the load-mux fanout local
    // and removes the compare/increment path at 375 MHz.
    reg [4:0] phase_b, phase_g, phase_r, phase_clk;
    // phase[4] starts set so the load edge matches the original registered
    // compare (shift_ld) phase relative to GSR reset/power-on.
    initial begin
        phase_b = 5'b10000;
        phase_g = 5'b10000;
        phase_r = 5'b10000;
        phase_clk = 5'b10000;
    end

    always @(posedge clk_serial) begin
        phase_b <= {phase_b[3:0], phase_b[4]};
        phase_g <= {phase_g[3:0], phase_g[4]};
        phase_r <= {phase_r[3:0], phase_r[4]};
        phase_clk <= {phase_clk[3:0], phase_clk[4]};
    end

    assign tmds_shift_load = phase_b[4];

    always @(posedge clk_serial) begin
        if (reset) begin
            tmds_shift_0 <= 10'd0;
            tmds_shift_1 <= 10'd0;
            tmds_shift_2 <= 10'd0;
            shift_clock  <= 10'h3e0;
        end else begin
            // Fill the vacated top two bits with a non-constant value so
            // Yosys maps the load as a DI mux instead of driving the FF
            // async-reset pin from the load phase (which becomes the
            // 375 MHz critical path).  The duplicates shift out before the
            // next load, so behaviour is unchanged.
            tmds_shift_0 <= phase_b[4] ? tmds_internal_0 : {tmds_shift_0[9], tmds_shift_0[9], tmds_shift_0[9:2]};
            tmds_shift_1 <= phase_g[4] ? tmds_internal_1 : {tmds_shift_1[9], tmds_shift_1[9], tmds_shift_1[9:2]};
            tmds_shift_2 <= phase_r[4] ? tmds_internal_2 : {tmds_shift_2[9], tmds_shift_2[9], tmds_shift_2[9:2]};
            shift_clock  <= phase_clk[4] ? 10'h3e0 : {shift_clock[9], shift_clock[9], shift_clock[9:2]};
        end
    end

    // ODDR reset held low (same as working xgsoc hdmi_interface)
    ODDRX1F ddr_b (
        .D0(tmds_shift_0[0]), .D1(tmds_shift_0[1]),
        .Q(tmds_p[0]), .SCLK(clk_serial), .RST(1'b0)
    );
    ODDRX1F ddr_g (
        .D0(tmds_shift_1[0]), .D1(tmds_shift_1[1]),
        .Q(tmds_p[1]), .SCLK(clk_serial), .RST(1'b0)
    );
    ODDRX1F ddr_r (
        .D0(tmds_shift_2[0]), .D1(tmds_shift_2[1]),
        .Q(tmds_p[2]), .SCLK(clk_serial), .RST(1'b0)
    );

    generate
        if (TMDS_CLOCK_DDR) begin : clock_ddr
            ODDRX1F ddr_clk (
                .D0(shift_clock[0]), .D1(shift_clock[1]),
                .Q(tmds_p[3]), .SCLK(clk_serial), .RST(1'b0)
            );
        end else begin : clock_sdr
            assign tmds_p[3] = clk_pixel;
        end
    endgenerate

    generate
        if (TMDS_DIFFERENTIAL) begin : diff_n
            ODDRX1F ddr_b_n (
                .D0(~tmds_shift_0[0]), .D1(~tmds_shift_0[1]),
                .Q(tmds_n[0]), .SCLK(clk_serial), .RST(1'b0)
            );
            ODDRX1F ddr_g_n (
                .D0(~tmds_shift_1[0]), .D1(~tmds_shift_1[1]),
                .Q(tmds_n[1]), .SCLK(clk_serial), .RST(1'b0)
            );
            ODDRX1F ddr_r_n (
                .D0(~tmds_shift_2[0]), .D1(~tmds_shift_2[1]),
                .Q(tmds_n[2]), .SCLK(clk_serial), .RST(1'b0)
            );
            if (TMDS_CLOCK_DDR) begin
                ODDRX1F ddr_clk_n (
                    .D0(~shift_clock[0]), .D1(~shift_clock[1]),
                    .Q(tmds_n[3]), .SCLK(clk_serial), .RST(1'b0)
                );
            end else begin
                assign tmds_n[3] = ~clk_pixel;
            end
        end else begin : no_diff_n
            assign tmds_n = 4'b0000;
        end
    endgenerate

endmodule
