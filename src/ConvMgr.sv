//  MODULE DESCRIPTION:
//  This module is responsible of subdividing the Image ROM data into equal sized
//  packets to be fed into each or any existing *ConvProc* modules. 

import Conv_lib::*;
module ConvMgr_exp #(
    parameter int IMG_W   = 640,
    parameter int IMG_H   = 480,
    parameter int IMG_SEC = IMG_H / 3
)(
    In_clk, In_rst, out_pkt, out_x, out_y, In_px_a, In_px_b, In_px_c, In_valid, out_valid
);
// IO Definition ================================
    input  logic                     In_clk, In_rst;
    input  logic                     In_valid;
    input  logic [7:0]               In_px_a;
    input  logic [7:0]               In_px_b;
    input  logic [7:0]               In_px_c;
    output logic [$clog2(IMG_W)-1:0] out_x;
    output logic [$clog2(IMG_H)-1:0] out_y;
    output logic                     out_valid;
    output mpkt_t                    out_pkt;
// IO Definition [END] ==========================

    // Packed 2-row shift line buffers: [15:8] = prev1 (mid), [7:0] = prev2 (top)
    logic [15:0] line_buf_a [0:IMG_W-1];
    logic [15:0] line_buf_b [0:IMG_W-1];
    logic [15:0] line_buf_c [0:IMG_W-1];

    // Packed seam buffer: [15:8] = Band C row 0, [7:0] = Band B row 0
    logic [15:0] seam_bc [0:IMG_W-1];

    logic [9:0] In_x;
    logic [7:0] In_y;
    logic       scan_rst;
    logic [9:0] flush_x;

    always_ff @(posedge In_clk or posedge In_rst) begin
        if (In_rst) begin
            In_x     <= 10'd0;
            In_y     <= 8'd0;
            scan_rst <= 1'b0;
            flush_x  <= 10'd0;
        end else if (In_valid) begin
            if (In_x == IMG_W - 1) begin
                In_x <= 10'd0;
                if (In_y == IMG_SEC - 1) begin
                    scan_rst <= 1'b1;
                    flush_x  <= 10'd0;
                end else begin
                    In_y <= In_y + 8'd1;
                end
            end else begin
                In_x <= In_x + 10'd1;
            end
        end else if (scan_rst) begin
            if (flush_x == IMG_W) begin
                scan_rst <= 1'b0;
            end else begin
                flush_x <= flush_x + 10'd1;
            end
        end
    end

    logic       s1_valid, s1_is_flush, s1_final_px;
    logic [7:0] s1_px_a, s1_px_b, s1_px_c;
    logic [9:0] s1_x;
    logic [7:0] s1_y;

    // Synchronous BSRAM Read (at act_x) and Full-Word 16-Bit Write (at s1_x)
    logic        act_en;
    logic [9:0]  act_x;
    logic [7:0]  act_y;
    logic [15:0] rd_line_a, rd_line_b, rd_line_c;
    logic [7:0]  rd_seam_b, rd_seam_c;

    assign act_en = In_valid || (scan_rst && flush_x < IMG_W);
    assign act_x  = In_valid ? In_x : flush_x;
    assign act_y  = In_valid ? In_y : IMG_SEC[7:0];

    always_ff @(posedge In_clk) begin
        if (In_valid && In_y == 8'd0) begin
            seam_bc[act_x] <= {In_px_c, In_px_b};
        end
        {rd_seam_c, rd_seam_b} <= seam_bc[act_x];

        if (act_en) begin
            rd_line_a <= line_buf_a[act_x];
            rd_line_b <= line_buf_b[act_x];
            rd_line_c <= line_buf_c[act_x];
        end

        if (s1_valid) begin
            line_buf_a[s1_x] <= {s1_px_a, rd_line_a[15:8]};
            line_buf_b[s1_x] <= {s1_px_b, rd_line_b[15:8]};
            line_buf_c[s1_x] <= {s1_px_c, rd_line_c[15:8]};
        end
    end

    always_ff @(posedge In_clk or posedge In_rst) begin
        if (In_rst) begin
            s1_valid    <= 1'b0;
            s1_is_flush <= 1'b0;
            s1_final_px <= 1'b0;
            s1_px_a     <= 8'd0;
            s1_px_b     <= 8'd0;
            s1_px_c     <= 8'd0;
            s1_x        <= 10'd0;
            s1_y        <= 8'd0;
        end else begin
            s1_valid    <= act_en;
            s1_is_flush <= !In_valid && scan_rst && (flush_x < IMG_W);
            s1_final_px <= !In_valid && scan_rst && (flush_x == IMG_W);
            s1_px_a     <= In_valid ? In_px_a : 8'd0;
            s1_px_b     <= In_valid ? In_px_b : 8'd0;
            s1_px_c     <= In_valid ? In_px_c : 8'd0;
            s1_x        <= act_x;
            s1_y        <= act_y;
        end
    end

    logic [7:0] sr_a [0:2][0:2], sr_b [0:2][0:2], sr_c [0:2][0:2];

    wire [7:0] bot_a = s1_is_flush ? rd_seam_b : s1_px_a;
    wire [7:0] bot_b = s1_is_flush ? rd_seam_c : s1_px_b;
    wire [7:0] bot_c = s1_is_flush ? 8'd0      : s1_px_c;

    wire [7:0] top_a = (s1_y >= 8'd2) ? rd_line_a[7:0]  : 8'd0;
    wire [7:0] top_b = (s1_y >= 8'd2) ? rd_line_b[7:0]  : 8'd0;
    wire [7:0] top_c = (s1_y >= 8'd2) ? rd_line_c[7:0]  : 8'd0;

    wire [7:0] mid_a = (s1_y >= 8'd1) ? rd_line_a[15:8] : 8'd0;
    wire [7:0] mid_b = (s1_y >= 8'd1) ? rd_line_b[15:8] : 8'd0;
    wire [7:0] mid_c = (s1_y >= 8'd1) ? rd_line_c[15:8] : 8'd0;

    always_ff @(posedge In_clk or posedge In_rst) begin
        if (In_rst) begin
            out_valid <= 1'b0;
            out_x     <= '0;
            out_y     <= '0;
            out_pkt   <= '0;
            for (int r = 0; r < 3; r++)
                for (int c = 0; c < 3; c++) begin
                    sr_a[r][c] <= 8'd0;
                    sr_b[r][c] <= 8'd0;
                    sr_c[r][c] <= 8'd0;
                end
        end else begin
            out_valid <= 1'b0;

            if (s1_valid) begin
                for (int r = 0; r < 3; r++) begin
                    sr_a[r][0] <= sr_a[r][1]; sr_a[r][1] <= sr_a[r][2];
                    sr_b[r][0] <= sr_b[r][1]; sr_b[r][1] <= sr_b[r][2];
                    sr_c[r][0] <= sr_c[r][1]; sr_c[r][1] <= sr_c[r][2];
                end
                sr_a[0][2] <= top_a; sr_a[1][2] <= mid_a; sr_a[2][2] <= bot_a;
                sr_b[0][2] <= top_b; sr_b[1][2] <= mid_b; sr_b[2][2] <= bot_b;
                sr_c[0][2] <= top_c; sr_c[1][2] <= mid_c; sr_c[2][2] <= bot_c;

                if (s1_x == 10'd0 && s1_y >= 8'd2) begin
                    out_valid <= 1'b1;
                    out_x     <= 10'd639;
                    out_y     <= {1'b0, s1_y - 8'd2};
                    for (int r = 0; r < 3; r++) begin
                        out_pkt.a[r][0] <= sr_a[r][1]; out_pkt.a[r][1] <= sr_a[r][2]; out_pkt.a[r][2] <= 8'd0;
                        out_pkt.b[r][0] <= sr_b[r][1]; out_pkt.b[r][1] <= sr_b[r][2]; out_pkt.b[r][2] <= 8'd0;
                        out_pkt.c[r][0] <= sr_c[r][1]; out_pkt.c[r][1] <= sr_c[r][2]; out_pkt.c[r][2] <= 8'd0;
                    end
                end else if (s1_y >= 8'd1 && s1_x >= 10'd1) begin
                    out_valid <= 1'b1;
                    out_x     <= s1_x - 10'd1;
                    out_y     <= {1'b0, s1_y - 8'd1};
                    for (int r = 0; r < 3; r++) begin
                        out_pkt.a[r][0] <= (s1_x == 10'd1) ? 8'd0 : sr_a[r][1];
                        out_pkt.a[r][1] <= sr_a[r][2];
                        out_pkt.a[r][2] <= (r == 0) ? top_a : (r == 1) ? mid_a : bot_a;

                        out_pkt.b[r][0] <= (s1_x == 10'd1) ? 8'd0 : sr_b[r][1];
                        out_pkt.b[r][1] <= sr_b[r][2];
                        out_pkt.b[r][2] <= (r == 0) ? top_b : (r == 1) ? mid_b : bot_b;

                        out_pkt.c[r][0] <= (s1_x == 10'd1) ? 8'd0 : sr_c[r][1];
                        out_pkt.c[r][1] <= sr_c[r][2];
                        out_pkt.c[r][2] <= (r == 0) ? top_c : (r == 1) ? mid_c : bot_c;
                    end
                end
            end else if (s1_final_px) begin
                out_valid <= 1'b1;
                out_x     <= 10'd639;
                out_y     <= 9'd159;
                for (int r = 0; r < 3; r++) begin
                    out_pkt.a[r][0] <= sr_a[r][1]; out_pkt.a[r][1] <= sr_a[r][2]; out_pkt.a[r][2] <= 8'd0;
                    out_pkt.b[r][0] <= sr_b[r][1]; out_pkt.b[r][1] <= sr_b[r][2]; out_pkt.b[r][2] <= 8'd0;
                    out_pkt.c[r][0] <= sr_c[r][1]; out_pkt.c[r][1] <= sr_c[r][2]; out_pkt.c[r][2] <= 8'd0;
                end
            end
        end
    end
endmodule
