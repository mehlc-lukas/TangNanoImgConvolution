module DVI_TX(
    In_clk27,
    In_rst,
    In_r,
    In_g,
    In_b,
    In_hsync,
    In_vsync,
    In_de,
    out_px_clk,
    out_pll_lock,
    tmds_clk_p,
    tmds_clk_n,
    tmds_d_p,
    tmds_d_n
);

    input logic In_clk27, In_rst;
    input logic In_hsync, In_vsync, In_de;
    input logic [7:0] In_r, In_g, In_b;
    
    output logic out_px_clk, out_pll_lock;
    output logic tmds_clk_p, tmds_clk_n;
    output logic [2:0] tmds_d_p, tmds_d_n;
    
    logic tmds_clk5; // Serial CLK (126 MHz)
    logic px_clk; // 25.2 MHz Clk
    logic pll_lock;
    logic ser_rst;
    
    assign out_px_clk = px_clk;
    assign out_pll_lock = pll_lock;
    assign ser_rst = In_rst | ~pll_lock;
    
// PLL Boost to 126MHz ==========================
    rPLL #(
        .FCLKIN         ("27"),
        .DYN_IDIV_SEL   ("false"),
        .IDIV_SEL       (2),
        .DYN_FBDIV_SEL  ("false"),
        .FBDIV_SEL      (13),
        .DYN_ODIV_SEL   ("false"),
        .ODIV_SEL       (8),
        .PSDA_SEL       ("0000"),
        .DYN_DA_EN      ("true"),
        .DUTYDA_SEL     ("1000"),
        .CLKOUT_FT_DIR  (1'b1),
        .CLKOUTP_FT_DIR (1'b1),
        .CLKOUT_DLY_STEP(0),
        .CLKOUTP_DLY_STEP(0),
        .CLKFB_SEL      ("internal"),
        .CLKOUT_BYPASS  ("false"),
        .CLKOUTP_BYPASS ("false"),
        .CLKOUTD_BYPASS ("false"),
        .CLKOUTD_SRC    ("CLKOUT"),
        .CLKOUTD3_SRC   ("CLKOUT"),
        .DEVICE         ("GW2AR-18C")
    ) u_pll (
        .CLKIN   (In_clk27),
        .CLKFB   (1'b0),
        .RESET   (In_rst),
        .RESET_P (1'b0),
        .IDSEL   (6'd0),
        .FBDSEL  (6'd0),
        .ODSEL   (6'd0),
        .PSDA    (4'd0),
        .DUTYDA  (4'd0),
        .FDLY    (4'd0),
        .CLKOUT  (tmds_clk5),
        .LOCK    (pll_lock),
        .CLKOUTP (),
        .CLKOUTD (),
        .CLKOUTD3()
    );
    
    CLKDIV #(
        .DIV_MODE ("5"),
        .GSREN ("false")
    ) u_clkdiv (
        .CLKOUT (px_clk),
        .HCLKIN (tmds_clk5),
        .RESETN (~ser_rst),
        .CALIB  (1'b1)
    );
// PLL Boost to 126MHz [END] ====================
// TMDS 
    logic [9:0] tmds_ch [0:2];
     DVI_Tmds u_enc_b (
        .In_px_clk  (px_clk),
        .In_rst     (ser_rst),
        .In_data    (In_b),
        .In_ctrl    ({In_vsync, In_hsync}),
        .In_de      (In_de),
        .out_tmds   (tmds_ch[0])
    );

     DVI_Tmds u_enc_g (
        .In_px_clk  (px_clk),
        .In_rst     (ser_rst),
        .In_data    (In_g),
        .In_ctrl    (2'b00),
        .In_de      (In_de),
        .out_tmds   (tmds_ch[1])
    );

     DVI_Tmds u_enc_r (
        .In_px_clk  (px_clk),
        .In_rst     (ser_rst),
        .In_data    (In_r),
        .In_ctrl    (2'b00),
        .In_de      (In_de),
        .out_tmds   (tmds_ch[2])
    );
    
    logic [2:0] tmds_ser;
    logic clk_ser;
    
    genvar ch;
    generate
        for (ch = 0; ch < 3; ch++) begin : gen_tmds_data
            OSER10 #(
                .GSREN ("false"),
                .LSREN ("true")
            ) u_oser_data (
                .Q     (tmds_ser[ch]),
                .D0    (tmds_ch[ch][0]),
                .D1    (tmds_ch[ch][1]),
                .D2    (tmds_ch[ch][2]),
                .D3    (tmds_ch[ch][3]),
                .D4    (tmds_ch[ch][4]),
                .D5    (tmds_ch[ch][5]),
                .D6    (tmds_ch[ch][6]),
                .D7    (tmds_ch[ch][7]),
                .D8    (tmds_ch[ch][8]),
                .D9    (tmds_ch[ch][9]),
                .PCLK  (px_clk),
                .FCLK  (tmds_clk5),
                .RESET (ser_rst)
            );

            ELVDS_OBUF u_obuf_data (
                .I  (tmds_ser[ch]),
                .O  (tmds_d_p[ch]),
                .OB (tmds_d_n[ch])
            );
        end
    endgenerate
    OSER10 #(
        .GSREN ("false"),
        .LSREN ("true")
    ) u_oser_clk (
        .Q     (clk_ser),
        .D0    (1'b0),
        .D1    (1'b0),
        .D2    (1'b0),
        .D3    (1'b0),
        .D4    (1'b0),
        .D5    (1'b1),
        .D6    (1'b1),
        .D7    (1'b1),
        .D8    (1'b1),
        .D9    (1'b1),
        .PCLK  (px_clk),
        .FCLK  (tmds_clk5),
        .RESET (ser_rst)
    );

    ELVDS_OBUF u_obuf_clk (
        .I  (clk_ser),
        .O  (tmds_clk_p),
        .OB (tmds_clk_n)
    );    
endmodule