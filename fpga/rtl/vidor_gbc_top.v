module vidor_gbc_top (
    input  wire       iCLK_48M,
    output wire [2:0] oHDMI_TX,
    output wire       oHDMI_CLK,
    input  wire       iSPI_SCK,
    input  wire       iSPI_MOSI,
    output wire       oSPI_MISO,
    input  wire       iSPI_CS
);

    // 1. PLL: genera 25 MHz (pixel clock) e 125 MHz (serializzatore DDR 5x = 250 Mbps) da 48 MHz
    wire clk_pix;
    wire clk_tmds;
    wire pll_locked;

    altpll #(
        .intended_device_family("Cyclone 10 LP"),
        .operation_mode("NORMAL"),
        .inclk0_input_frequency(20833), // 48 MHz = 20833 ps
        .clk0_multiply_by(25),
        .clk0_divide_by(48),            // 25.0 MHz pixel clock
        .clk1_multiply_by(125),
        .clk1_divide_by(48),            // 125.0 MHz DDR clock (2 bit/ciclo = 250 Mbps)
        .width_clock(5)
    ) main_pll (
        .inclk({1'b0, iCLK_48M}),
        .clk({clk_tmds, clk_pix}),
        .locked(pll_locked)
    );

    // 2. Ricevitore SPI Slave
    reg [7:0] joypad_reg = 8'hFF;
    reg [7:0] spi_shift  = 8'h00;
    reg [2:0] spi_cnt    = 3'd0;
    reg [2:0] sck_sync   = 3'b000;
    reg [2:0] cs_sync    = 3'b111;

    always @(posedge clk_pix) begin
        sck_sync <= {sck_sync[1:0], iSPI_SCK};
        cs_sync  <= {cs_sync[1:0],  iSPI_CS};

        if (cs_sync[2]) begin
            spi_cnt <= 3'd0;
        end else if (sck_sync[2:1] == 2'b01) begin
            spi_shift <= {spi_shift[6:0], iSPI_MOSI};
            spi_cnt   <= spi_cnt + 3'd1;
            if (spi_cnt == 3'd7)
                joypad_reg <= {spi_shift[6:0], iSPI_MOSI};
        end
    end

    assign oSPI_MISO = 1'b0;

    // 3. Generatore sincronismi VGA/HDMI 640x480 @ 60Hz
    reg [9:0] h_cnt = 10'd0;
    reg [9:0] v_cnt = 10'd0;

    always @(posedge clk_pix) begin
        if (h_cnt == 10'd799) begin
            h_cnt <= 10'd0;
            v_cnt <= (v_cnt == 10'd524) ? 10'd0 : (v_cnt + 10'd1);
        end else begin
            h_cnt <= h_cnt + 10'd1;
        end
    end

    wire active = (h_cnt < 10'd640) && (v_cnt < 10'd480);
    wire hsync  = (h_cnt >= 10'd656) && (h_cnt < 10'd752);
    wire vsync  = (v_cnt >= 10'd490) && (v_cnt < 10'd492);

    // Area Game Boy Color (160x144 scalata 3x = 480x432 centrata)
    wire in_gbc_screen = (h_cnt >= 10'd80) && (h_cnt < 10'd560) &&
                         (v_cnt >= 10'd24) && (v_cnt < 10'd456);

    wire [7:0] red   = in_gbc_screen ? (h_cnt[7:0] ^ {joypad_reg[3:0], 4'h0}) : 8'h18;
    wire [7:0] green = in_gbc_screen ? (v_cnt[7:0] ^ {joypad_reg[7:4], 4'h0}) : 8'h1C;
    wire [7:0] blue  = in_gbc_screen ? 8'hA0 : 8'h28;

    // 4. Encoder TMDS 8b/10b
    wire [9:0] tmds_r, tmds_g, tmds_b;
    tmds_encoder enc_r (.clk(clk_pix), .vd(red),   .cd(2'b00),         .vde(active), .tmds(tmds_r));
    tmds_encoder enc_g (.clk(clk_pix), .vd(green), .cd(2'b00),         .vde(active), .tmds(tmds_g));
    tmds_encoder enc_b (.clk(clk_pix), .vd(blue),  .cd({vsync,hsync}), .vde(active), .tmds(tmds_b));

    // Serializzatore DDR a 5 stati (2 bit per ciclo @ 125 MHz = 250 Mbps)
    reg [2:0] mod5 = 3'd0;
    reg [9:0] sh_r = 0, sh_g = 0, sh_b = 0, sh_c = 0;

    always @(posedge clk_tmds) begin
        if (mod5 == 3'd4) begin
            mod5 <= 3'd0;
            sh_r <= tmds_r;
            sh_g <= tmds_g;
            sh_b <= tmds_b;
            sh_c <= 10'b0000011111;
        end else begin
            mod5 <= mod5 + 3'd1;
            sh_r <= {2'b00, sh_r[9:2]};
            sh_g <= {2'b00, sh_g[9:2]};
            sh_b <= {2'b00, sh_b[9:2]};
            sh_c <= {2'b00, sh_c[9:2]};
        end
    end

    // Uscite DDR hardware Cyclone 10 LP (ALTDDIO_OUT)
    altddio_out #(
        .intended_device_family("Cyclone 10 LP"),
        .width(4)
    ) hdmi_ddio (
        .outclock(clk_tmds),
        .datain_h({sh_r[0], sh_g[0], sh_b[0], sh_c[0]}),
        .datain_l({sh_r[1], sh_g[1], sh_b[1], sh_c[1]}),
        .dataout({oHDMI_TX[2], oHDMI_TX[1], oHDMI_TX[0], oHDMI_CLK})
    );

endmodule

// Encoder TMDS 8b/10b standard per HDMI
module tmds_encoder (
    input  wire       clk,
    input  wire [7:0] vd,
    input  wire [1:0] cd,
    input  wire       vde,
    output reg  [9:0] tmds = 10'd0
);
    wire [3:0] n1d = vd[0]+vd[1]+vd[2]+vd[3]+vd[4]+vd[5]+vd[6]+vd[7];
    wire xnor_flag = (n1d > 4'd4) || (n1d == 4'd4 && vd[0] == 1'b0);

    wire [8:0] q_m;
    assign q_m[0] = vd[0];
    assign q_m[1] = xnor_flag ? ~(q_m[0] ^ vd[1]) : (q_m[0] ^ vd[1]);
    assign q_m[2] = xnor_flag ? ~(q_m[1] ^ vd[2]) : (q_m[1] ^ vd[2]);
    assign q_m[3] = xnor_flag ? ~(q_m[2] ^ vd[3]) : (q_m[2] ^ vd[3]);
    assign q_m[4] = xnor_flag ? ~(q_m[3] ^ vd[4]) : (q_m[3] ^ vd[4]);
    assign q_m[5] = xnor_flag ? ~(q_m[4] ^ vd[5]) : (q_m[4] ^ vd[5]);
    assign q_m[6] = xnor_flag ? ~(q_m[5] ^ vd[6]) : (q_m[5] ^ vd[6]);
    assign q_m[7] = xnor_flag ? ~(q_m[6] ^ vd[7]) : (q_m[6] ^ vd[7]);
    assign q_m[8] = ~xnor_flag;

    wire [3:0] n1q = q_m[0]+q_m[1]+q_m[2]+q_m[3]+q_m[4]+q_m[5]+q_m[6]+q_m[7];
    wire [3:0] n0q = 4'd8 - n1q;
    reg signed [4:0] dc_bias = 5'sd0;

    always @(posedge clk) begin
        if (!vde) begin
            dc_bias <= 5'sd0;
            case (cd)
                2'b00: tmds <= 10'b1101010100;
                2'b01: tmds <= 10'b0010101011;
                2'b10: tmds <= 10'b0101010100;
                2'b11: tmds <= 10'b1010101011;
            endcase
        end else begin
            if (dc_bias == 5'sd0 || n1q == n0q) begin
                tmds[9]   <= ~q_m[8];
                tmds[8]   <= q_m[8];
                tmds[7:0] <= q_m[8] ? q_m[7:0] : ~q_m[7:0];
                if (q_m[8] == 1'b0)
                    dc_bias <= dc_bias + $signed({1'b0, n0q}) - $signed({1'b0, n1q});
                else
                    dc_bias <= dc_bias + $signed({1'b0, n1q}) - $signed({1'b0, n0q});
            end else if ((dc_bias > 5'sd0 && n1q > n0q) || (dc_bias < 5'sd0 && n0q > n1q)) begin
                tmds[9]   <= 1'b1;
                tmds[8]   <= q_m[8];
                tmds[7:0] <= ~q_m[7:0];
                dc_bias   <= dc_bias + (q_m[8] ? 5'sd2 : 5'sd0) + $signed({1'b0, n0q}) - $signed({1'b0, n1q});
            end else begin
                tmds[9]   <= 1'b0;
                tmds[8]   <= q_m[8];
                tmds[7:0] <= q_m[7:0];
                dc_bias   <= dc_bias - (q_m[8] ? 5'sd0 : 5'sd2) + $signed({1'b0, n1q}) - $signed({1'b0, n0q});
            end
        end
    end
endmodule
