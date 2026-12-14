import Conv_lib::*;

module DVI_Top #(
    parameter int IMG_W = 640,
    parameter int IMG_H = 480
)(
    input  logic       In_clk27,
    input  logic       In_rst,
    input  logic       In_test_pat,
    // SD Card SPI Pins
    output logic       SCLK,
    output logic       MOSI,
    input  logic       MISO,
    output logic       CS_N,
    // Debug Status LEDs
    output logic [2:0] led_status,
    // HDMI TMDS Pins
    output logic       tmds_clk_p,
    output logic       tmds_clk_n,
    output logic [2:0] tmds_d_p,
    output logic [2:0] tmds_d_n
);
    smatrix_t kernel;
    always_comb begin
        kernel.m[0][0] = -8'sd1; kernel.m[0][1] = -8'sd1; kernel.m[0][2] = -8'sd1;
        kernel.m[1][0] = -8'sd1; kernel.m[1][1] =  8'sd8; kernel.m[1][2] = -8'sd1;
        kernel.m[2][0] = -8'sd1; kernel.m[2][1] = -8'sd1; kernel.m[2][2] = -8'sd1;
    end

    logic px_clk, pll_lock, sys_rst;
    assign sys_rst = In_rst | ~pll_lock;

    // 1. Interleaved 3-Band SD Card Streamer
    logic [7:0] sd_px_a, sd_px_b, sd_px_c;
    logic       sd_valid, sd_init_done, sd_frame_done, sd_err;
    assign led_status = ~{sd_err, sd_frame_done, sd_init_done}; // Active-low LEDs

    SD_Mgr u_sd (
        .In_clk    (In_clk27),
        .In_rst    (sys_rst),
        .SCLK      (SCLK),
        .MOSI      (MOSI),
        .MISO      (MISO),
        .CS_N      (CS_N),
        .out_px_a  (sd_px_a),
        .out_px_b  (sd_px_b),
        .out_px_c  (sd_px_c),
        .out_valid (sd_valid),
        .out_init  (sd_init_done),
        .out_frame (sd_frame_done),
        .out_err   (sd_err)
    );

    // 2. Parallel 3x3 Line Buffer (emits mpkt_t)
    mpkt_t                    w_img_pkt;
    logic [$clog2(IMG_W)-1:0] w_x, w_x_d;
    logic [$clog2(IMG_H)-1:0] w_y, w_y_d;
    logic                     w_valid, w_enb_d;

    ConvMgr_exp u_lbuf (
        .In_clk    (In_clk27),
        .In_rst    (sys_rst),
        .In_px_a   (sd_px_a),
        .In_px_b   (sd_px_b),
        .In_px_c   (sd_px_c),
        .In_valid  (sd_valid),
        .out_pkt   (w_img_pkt),
        .out_x     (w_x),
        .out_y     (w_y),
        .out_valid (w_valid)
    );

    // 3. Three Parallel Pipelined Convolution Processors
    logic signed [19:0] w_res_a, w_res_b, w_res_c;

    ConvProc_pipelined u_proc_a (
        .In_clk    (In_clk27),
        .In_rst    (sys_rst),
        .In_kernel (kernel),
        .In_img    (w_img_pkt.a),
        .In_x      (w_x),
        .In_y      (w_y),
        .In_valid  (w_valid),
        .out_res   (w_res_a),
        .out_x     (w_x_d),
        .out_y     (w_y_d),
        .out_valid (w_enb_d)
    );

    ConvProc_pipelined u_proc_b (
        .In_clk    (In_clk27),
        .In_rst    (sys_rst),
        .In_kernel (kernel),
        .In_img    (w_img_pkt.b),
        .In_x      (w_x),
        .In_y      (w_y),
        .In_valid  (w_valid),
        .out_res   (w_res_b),
        .out_x     (),
        .out_y     (),
        .out_valid ()
    );

    ConvProc_pipelined u_proc_c (
        .In_clk    (In_clk27),
        .In_rst    (sys_rst),
        .In_kernel (kernel),
        .In_img    (w_img_pkt.c),
        .In_x      (w_x),
        .In_y      (w_y),
        .In_valid  (w_valid),
        .out_res   (w_res_c),
        .out_x     (),
        .out_y     (),
        .out_valid ()
    );

    // 4. Parallel 3-Bank Framebuffer & DVI Output
    logic [9:0] rd_x, rd_y;
    logic       hsync, vsync, de;
    logic [7:0] px_val;

    DVIRom_exp u_rom (
        .In_clk      (In_clk27),
        .In_rd_clk   (px_clk),
        .In_test_pat (In_test_pat),
        .In_enb      (w_enb_d),
        .In_value_a  (w_res_a),
        .In_value_b  (w_res_b),
        .In_value_c  (w_res_c),
        .In_x        (w_x_d),
        .In_y        (w_y_d),
        .In_rd_x     (rd_x),
        .In_rd_y     (rd_y),
        .out_px      (px_val)
    );

    DVI_timings u_timing (
        .In_px_clk (px_clk),
        .In_rst    (sys_rst),
        .out_rd_x  (rd_x),
        .out_rd_y  (rd_y),
        .out_hsync (hsync),
        .out_vsync (vsync),
        .out_de    (de)
    );

    DVI_TX u_dvi (
        .In_clk27     (In_clk27),
        .In_rst       (In_rst),
        .In_r         (px_val),
        .In_g         (px_val),
        .In_b         (px_val),
        .In_hsync     (hsync),
        .In_vsync     (vsync),
        .In_de        (de),
        .out_px_clk   (px_clk),
        .out_pll_lock (pll_lock),
        .tmds_clk_p   (tmds_clk_p),
        .tmds_clk_n   (tmds_clk_n),
        .tmds_d_p     (tmds_d_p),
        .tmds_d_n     (tmds_d_n)
    );
endmodule
    
