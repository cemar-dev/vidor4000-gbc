
module vidor_gbc_top (
    input  wire       iCLK_48M,
    output wire [2:0] oHDMI_TX,
    output wire       oHDMI_CLK,
    input  wire       iSPI_SCK,
    input  wire       iSPI_MOSI,
    output wire       oSPI_MISO,
    input  wire       iSPI_CS
);

    // ============================================================
    // CLOCK
    // ============================================================

    wire clk_pix;
    wire pll_locked;

    altpll #(
        .intended_device_family("Cyclone 10 LP"),
        .operation_mode("NORMAL"),
        .inclk0_input_frequency(20833),
        .clk0_multiply_by(25),
        .clk0_divide_by(48),
        .width_clock(5)
    ) main_pll (
        .inclk({1'b0, iCLK_48M}),
        .clk({4'b0000, clk_pix}),
        .locked(pll_locked)
    );

    // ============================================================
    // SPI - RICEZIONE JOYPAD
    // ============================================================

    reg [7:0] joypad_reg = 8'hFF;
    reg [7:0] spi_shift = 8'h00;

    reg [2:0] spi_cnt = 3'd0;
    reg [2:0] sck_sync = 3'b000;
    reg [2:0] cs_sync = 3'b111;

    always @(posedge clk_pix) begin
        sck_sync <= {sck_sync[1:0], iSPI_SCK};
        cs_sync  <= {cs_sync[1:0], iSPI_CS};

        if (cs_sync[2]) begin
            spi_cnt <= 3'd0;
        end
        else if (sck_sync[2:1] == 2'b01) begin
            spi_shift <= {spi_shift[6:0], iSPI_MOSI};
            spi_cnt <= spi_cnt + 3'd1;

            if (spi_cnt == 3'd7)
                joypad_reg <= {spi_shift[6:0], iSPI_MOSI};
        end
    end

    assign oSPI_MISO = 1'b0;

    // ============================================================
    // VIDEO VGA 640x480
    // ============================================================

    reg [9:0] h_cnt = 10'd0;
    reg [9:0] v_cnt = 10'd0;

    always @(posedge clk_pix) begin
        if (!pll_locked) begin
            h_cnt <= 10'd0;
            v_cnt <= 10'd0;
        end
        else begin
            if (h_cnt == 10'd799) begin
                h_cnt <= 10'd0;

                if (v_cnt == 10'd524)
                    v_cnt <= 10'd0;
                else
                    v_cnt <= v_cnt + 10'd1;
            end
            else begin
                h_cnt <= h_cnt + 10'd1;
            end
        end
    end

    wire active_video =
        (h_cnt < 10'd640) &&
        (v_cnt < 10'd480);

    wire gbc_area =
        (h_cnt >= 10'd80) &&
        (h_cnt < 10'd560) &&
        (v_cnt >= 10'd24) &&
        (v_cnt < 10'd456);

    // ============================================================
    // TEST PATTERN
    // ============================================================

    wire [7:0] red;
    wire [7:0] green;
    wire [7:0] blue;

    assign red =
        !active_video ? 8'h00 :
        gbc_area ? h_cnt[7:0] : 8'h20;

    assign green =
        !active_video ? 8'h00 :
        gbc_area ? v_cnt[7:0] : 8'h20;

    assign blue =
        !active_video ? 8'h00 :
        gbc_area ? 8'hA0 : 8'h20;

    // ============================================================
    // HDMI OUTPUT
    // Temporaneamente inattive fino alla verifica del TX
    // differenziale ufficiale della MKR Vidor 4000.
    // ============================================================

    assign oHDMI_TX  = 3'b000;
    assign oHDMI_CLK = 1'b0;

endmodule
