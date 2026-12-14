// SPDX-License-Identifier: MIT
// Ported from hdl-util/hdmi packet_assembler.sv (Verilog-2001)

module hdmi_packet_assembler (
    input  wire        clk_pixel,
    input  wire        reset,
    input  wire        data_island_period,
    input  wire [8:0]  packet_bits,
    output wire [8:0]  packet_data,
    output reg  [4:0]  counter
);

    reg [7:0] parity_0;
    reg [7:0] parity_1;
    reg [7:0] parity_2;
    reg [7:0] parity_3;
    reg [7:0] parity_4;

    // packet_bits carries the selected header bit (bit 8), one bit from each
    // subpacket at counter*2 (bits 7:4), and the same at counter*2 + 1
    // (bits 3:0). The parity bytes are still local, so the packet_data bits
    // that come from parity are selected here instead of in the sidebar.
    wire       h_bit = packet_bits[8];
    wire [3:0] s_bit = packet_bits[7:4];
    wire [3:0] s_bit_n = packet_bits[3:0];

    // In the parity phase (counter >= 28) the packet bit comes from the local
    // parity byte instead of the sidebar. counter*2 - 56 == 2*(counter-28),
    // so the index is just a shift of the low counter bits.
    wire [2:0] p_idx  = {counter[1:0], 1'b0};
    wire [2:0] p_idx_n = p_idx + 3'd1;

    wire h_sel = (counter >= 5'd24) ? parity_4[counter[2:0]] : h_bit;
    wire p0    = (counter >= 5'd28) ? parity_0[p_idx]   : s_bit[0];
    wire p1    = (counter >= 5'd28) ? parity_1[p_idx]   : s_bit[1];
    wire p2    = (counter >= 5'd28) ? parity_2[p_idx]   : s_bit[2];
    wire p3    = (counter >= 5'd28) ? parity_3[p_idx]   : s_bit[3];
    wire p0_n  = (counter >= 5'd28) ? parity_0[p_idx_n] : s_bit_n[0];
    wire p1_n  = (counter >= 5'd28) ? parity_1[p_idx_n] : s_bit_n[1];
    wire p2_n  = (counter >= 5'd28) ? parity_2[p_idx_n] : s_bit_n[2];
    wire p3_n  = (counter >= 5'd28) ? parity_3[p_idx_n] : s_bit_n[3];

    wire [7:0] parity_next_0;
    wire [7:0] parity_next_1;
    wire [7:0] parity_next_2;
    wire [7:0] parity_next_3;
    wire [7:0] parity_next_4;
    wire [7:0] parity_next_next_0;
    wire [7:0] parity_next_next_1;
    wire [7:0] parity_next_next_2;
    wire [7:0] parity_next_next_3;

    assign packet_data = {
        p3_n, p2_n, p1_n, p0_n,
        p3,   p2,   p1,   p0,
        h_sel
    };

    function [7:0] next_ecc;
        input [7:0] ecc;
        input       next_bch_bit;
        begin
            next_ecc = (ecc >> 1) ^ ((ecc[0] ^ next_bch_bit) ? 8'b10000011 : 8'd0);
        end
    endfunction

    assign parity_next_0 = next_ecc(parity_0, s_bit[0]);
    assign parity_next_1 = next_ecc(parity_1, s_bit[1]);
    assign parity_next_2 = next_ecc(parity_2, s_bit[2]);
    assign parity_next_3 = next_ecc(parity_3, s_bit[3]);
    assign parity_next_4 = next_ecc(parity_4, h_bit);

    assign parity_next_next_0 = next_ecc(parity_next_0, s_bit_n[0]);
    assign parity_next_next_1 = next_ecc(parity_next_1, s_bit_n[1]);
    assign parity_next_next_2 = next_ecc(parity_next_2, s_bit_n[2]);
    assign parity_next_next_3 = next_ecc(parity_next_3, s_bit_n[3]);

    always @(posedge clk_pixel) begin
        if (reset)
            counter <= 5'd0;
        else if (data_island_period)
            counter <= counter + 5'd1;
    end

    always @(posedge clk_pixel) begin
        if (reset) begin
            parity_0 <= 8'd0;
            parity_1 <= 8'd0;
            parity_2 <= 8'd0;
            parity_3 <= 8'd0;
            parity_4 <= 8'd0;
        end else if (data_island_period) begin
            if (counter < 5'd28) begin
                parity_0 <= parity_next_next_0;
                parity_1 <= parity_next_next_1;
                parity_2 <= parity_next_next_2;
                parity_3 <= parity_next_next_3;
                if (counter < 5'd24)
                    parity_4 <= parity_next_4;
            end else if (counter == 5'd31) begin
                parity_0 <= 8'd0;
                parity_1 <= 8'd0;
                parity_2 <= 8'd0;
                parity_3 <= 8'd0;
                parity_4 <= 8'd0;
            end
        end else begin
            parity_0 <= 8'd0;
            parity_1 <= 8'd0;
            parity_2 <= 8'd0;
            parity_3 <= 8'd0;
            parity_4 <= 8'd0;
        end
    end

endmodule
