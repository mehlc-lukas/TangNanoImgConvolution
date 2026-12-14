import Conv_lib::*;
module SD_Mgr #(
    parameter int B_SECTORS = 200, // (640*160)/512 = 200 sectors per band
    parameter int C_SECTORS = 2    // 1024 bytes per band chunk (100 chunks)
)(
    In_clk,
    In_rst,
    SCLK,
    MOSI,
    MISO,
    CS_N,
    out_px_a,
    out_px_b,
    out_px_c,
    out_valid,
    out_init,
    out_frame,
    out_err
);
    input logic In_clk, In_rst;
    input logic MISO;

    output logic SCLK, MOSI, CS_N;
    output logic [7:0] out_px_a, out_px_b, out_px_c;
    output logic out_valid;
    output logic out_frame, out_init, out_err;

    localparam int T_CHUNKS = B_SECTORS / C_SECTORS; // 100
    localparam int C_BYTES  = C_SECTORS * 512;       // 1024

    // 3-Band Staging Buffers (1 BSRAM per band)
    logic [7:0] buf_a [0:C_BYTES-1];
    logic [7:0] buf_b [0:C_BYTES-1];
    logic [7:0] buf_c [0:C_BYTES-1];

    // SPI & Protocol Registers
    sdstate_t state;
    logic sd_clk;
    logic [6:0] clk_ctr;
    logic [3:0] bit_ctr;
    logic [7:0] tx_sreg, rx_sreg, rx_byte;
    logic xfer_up, xfer_dn;

    logic [3:0] sd_byt_idx;
    logic [9:0] sd_data_ctr;
    logic [15:0] sd_retry_ctr;
    logic [6:0] sd_chunk_idx;     // 0 .. 99
    logic [1:0] sd_band_idx;      // 0 = A, 1 = B, 2 = C
    logic sd_sec_in_chunk;        // 0 .. 1
    logic sd_is_sdhc;
    logic sd_is_v2;
    logic [31:0] sd_r7_ocr;

    task automatic start_byte(input logic [7:0] byt);
        tx_sreg <= byt;
        MOSI <= byt[7];
        bit_ctr <= 4'd0;
        clk_ctr <= 7'd0;
        SCLK <= 1'b0;
        xfer_up <= 1'b1;
    endtask

    // 3-Band Sector Addressing
    logic [31:0] sd_band_base, sd_sector_idx, sd_sector_addr_w;
    always_comb begin
        case(sd_band_idx)
            2'd0:    sd_band_base = 32'd0;
            2'd1:    sd_band_base = 32'd200;
            default: sd_band_base = 32'd400;
        endcase
        sd_sector_idx    = sd_band_base + {24'd0, sd_chunk_idx, 1'b0} + {31'd0, sd_sec_in_chunk};
        sd_sector_addr_w = sd_is_sdhc ? sd_sector_idx : (sd_sector_idx << 9);
    end

    logic [47:0] sd_cmd_w;
    always_comb begin
        case(state)
            S_CMD0:     sd_cmd_w = 48'h40_00000000_95;
            S_CMD8:     sd_cmd_w = 48'h48_000001AA_87;
            S_CMD55:    sd_cmd_w = 48'h77_00000000_65;
            S_ACMD41:   sd_cmd_w = {8'h69, sd_is_v2 ? 32'h40000000 : 32'h00000000, 8'h77};
            S_CMD58:    sd_cmd_w = 48'h7A_00000000_FD;
            S_READ_CMD: sd_cmd_w = {8'h51, sd_sector_addr_w, 8'hFF};
            default:    sd_cmd_w = 48'hFF_FFFFFFFF_FF;
        endcase
    end

    // Staging Buffer Write & Lockstep Drain Ports
    logic buf_wr_en;
    logic [9:0] buf_wr_addr;
    logic [10:0] drain_ctr;
    logic drain_valid_d;
    logic [7:0] rd_a, rd_b, rd_c;

    assign buf_wr_addr = {sd_sec_in_chunk, sd_data_ctr[8:0]};

    always_ff@(posedge In_clk)begin
        if(buf_wr_en)begin
            case(sd_band_idx)
                2'd0: buf_a[buf_wr_addr] <= rx_byte;
                2'd1: buf_b[buf_wr_addr] <= rx_byte;
                2'd2: buf_c[buf_wr_addr] <= rx_byte;
            endcase
        end
        rd_a <= buf_a[drain_ctr[9:0]];
        rd_b <= buf_b[drain_ctr[9:0]];
        rd_c <= buf_c[drain_ctr[9:0]];
    end

    // Unified Single-Driver SPI Shifter & SD Protocol FSM
    always_ff@(posedge In_clk, posedge In_rst)begin
        if(In_rst)begin
            clk_ctr <= 7'd0;
            bit_ctr <= 4'd0;
            SCLK <= 1'b0;
            MOSI <= 1'b1;
            tx_sreg <= 8'hFF;
            rx_sreg <= 8'h00;
            rx_byte <= 8'h00;
            xfer_up <= 1'b0;
            xfer_dn <= 1'b0;

            state <= S_POWERUP;
            CS_N <= 1'b1;
            sd_clk <= 1'b0;
            sd_byt_idx <= 4'd0;
            sd_data_ctr <= 10'd0;
            sd_retry_ctr <= 16'd0;
            sd_chunk_idx <= 7'd0;
            sd_band_idx <= 2'd0;
            sd_sec_in_chunk <= 1'b0;
            sd_is_sdhc <= 1'b0;
            sd_is_v2 <= 1'b0;
            sd_r7_ocr <= 32'd0;
            buf_wr_en <= 1'b0;
            drain_ctr <= 11'd0;
            drain_valid_d <= 1'b0;
            out_px_a <= 8'd0;
            out_px_b <= 8'd0;
            out_px_c <= 8'd0;
            out_valid <= 1'b0;
            out_init <= 1'b0;
            out_frame <= 1'b0;
            out_err <= 1'b0;
        end else begin
            xfer_dn <= 1'b0;
            buf_wr_en <= 1'b0;
            drain_valid_d <= 1'b0;
            out_valid <= drain_valid_d;
            if(drain_valid_d)begin
                out_px_a <= rd_a;
                out_px_b <= rd_b;
                out_px_c <= rd_c;
            end

            // SPI Byte Shifter
            if(xfer_up)begin
                if(sd_clk && clk_ctr == 7'd0 || !sd_clk && clk_ctr == 7'd63) begin
                    clk_ctr <= 7'd0;
                    if(!SCLK)begin
                        SCLK <= 1'b1;
                        rx_sreg <= {rx_sreg[6:0], MISO};
                    end else begin
                        SCLK <= 1'b0;
                        if(bit_ctr == 4'd7)begin
                            xfer_up <= 1'b0;
                            xfer_dn <= 1'b1;
                            rx_byte <= rx_sreg;
                        end else begin
                            bit_ctr <= bit_ctr + 4'd1;
                            tx_sreg <= {tx_sreg[6:0], 1'b1};
                            MOSI <= tx_sreg[6];
                        end
                    end
                end else begin
                    clk_ctr <= clk_ctr + 7'd1;
                end
            end

            // SD Protocol & Drain FSM
            if(state == S_DRAIN)begin
                if(drain_ctr < C_BYTES)begin
                    drain_valid_d <= 1'b1;
                    drain_ctr <= drain_ctr + 11'd1;
                end else if(!drain_valid_d)begin
                    if(sd_chunk_idx == T_CHUNKS - 1)begin
                        state <= S_DONE;
                    end else begin
                        sd_chunk_idx <= sd_chunk_idx + 7'd1;
                        sd_band_idx <= 2'd0;
                        sd_sec_in_chunk <= 1'b0;
                        sd_byt_idx <= 4'd0;
                        sd_retry_ctr <= 16'd0;
                        state <= S_READ_CMD;
                    end
                end
            end else if(!xfer_up && !xfer_dn)begin
                case(state)
                    S_POWERUP: begin
                        CS_N <= 1'b1;
                        if(sd_byt_idx < 4'd10)begin
                            sd_byt_idx <= sd_byt_idx + 4'd1;
                            start_byte(8'hFF);
                        end else begin
                            sd_byt_idx <= 4'd0;
                            sd_retry_ctr <= 16'd0;
                            state <= S_CMD0;
                        end
                    end

                    S_CMD0, S_CMD8, S_CMD55, S_ACMD41, S_CMD58: begin
                        CS_N <= 1'b0;
                        if(sd_byt_idx < 4'd6) begin
                            start_byte(sd_cmd_w[47 - sd_byt_idx*8 -: 8]);
                            sd_byt_idx <= sd_byt_idx + 4'd1;
                        end else begin
                            start_byte(8'hFF);
                        end
                    end

                    S_READ_CMD: begin
                        sd_clk <= 1'b1;
                        out_init <= 1'b1;
                        CS_N <= 1'b0;
                        if(sd_byt_idx < 4'd6) begin
                            start_byte(sd_cmd_w[47 - sd_byt_idx*8 -: 8]);
                            sd_byt_idx <= sd_byt_idx + 4'd1;
                        end else begin
                            start_byte(8'hFF);
                        end
                    end

                    S_WAIT:     start_byte(8'hFF);
                    S_READ_DAT: start_byte(8'hFF);
                    S_READ_CRC: start_byte(8'hFF);

                    S_NXT_SEC: begin
                        CS_N <= 1'b1;
                        start_byte(8'hFF);
                    end

                    S_DONE: begin
                        CS_N <= 1'b1;
                        out_frame <= 1'b1;
                    end

                    S_ERROR: begin
                        CS_N <= 1'b1;
                        out_err <= 1'b1;
                    end
                endcase
            end else if(xfer_dn) begin
                case(state)
                    S_CMD0: if(sd_byt_idx >= 4'd6) begin
                        if(rx_byte == 8'h01)begin
                            sd_byt_idx <= 4'd0;
                            sd_retry_ctr <= 16'd0;
                            state <= S_CMD8;
                        end else if(sd_retry_ctr > 16'd500)begin
                            state <= S_ERROR;
                        end else begin
                            sd_retry_ctr <= sd_retry_ctr + 16'd1;
                        end
                    end

                    S_CMD8: if(sd_byt_idx >= 4'd6) begin
                        if(sd_byt_idx == 4'd6 && !rx_byte[7]) begin
                            sd_is_v2 <= (rx_byte == 8'h01);
                            sd_byt_idx <= 4'd7;
                        end else if(sd_byt_idx >= 4'd7 && sd_byt_idx < 4'd10) begin
                            sd_byt_idx <= sd_byt_idx + 4'd1;
                        end else if(sd_byt_idx == 4'd10)begin
                            sd_byt_idx <= 4'd0;
                            sd_retry_ctr <= 16'd0;
                            state <= S_CMD55;
                        end else if(sd_retry_ctr > 16'd500)begin
                            state <= S_ERROR;
                        end else begin
                            sd_retry_ctr <= sd_retry_ctr + 16'd1;
                        end
                    end

                    S_CMD55: if(sd_byt_idx >= 4'd6)begin
                        if(!rx_byte[7]) begin
                            sd_byt_idx <= 4'd0;
                            state <= S_ACMD41;
                        end else if(sd_retry_ctr > 16'd2000) begin
                            state <= S_ERROR;
                        end else begin
                            sd_retry_ctr <= sd_retry_ctr + 16'd1;
                        end
                    end

                    S_ACMD41: if(sd_byt_idx >= 4'd6)begin
                        if(rx_byte == 8'h00)begin
                            sd_byt_idx <= 4'd0;
                            sd_retry_ctr <= 16'd0;
                            state <= S_CMD58;
                        end else if(!rx_byte[7]) begin
                            sd_byt_idx <= 4'd0;
                            sd_retry_ctr <= sd_retry_ctr + 16'd1;
                            state <= S_CMD55;
                        end else if(sd_retry_ctr > 16'd2000) begin
                            state <= S_ERROR;
                        end else begin
                            sd_retry_ctr <= sd_retry_ctr + 16'd1;
                        end
                    end

                    S_CMD58: if(sd_byt_idx >= 4'd6)begin
                        if(sd_byt_idx == 4'd6 && rx_byte == 8'h00)begin
                            sd_byt_idx <= 4'd7;
                        end else if(sd_byt_idx >= 4'd7 && sd_byt_idx < 4'd10) begin
                            sd_r7_ocr <= {sd_r7_ocr[23:0], rx_byte};
                            sd_byt_idx <= sd_byt_idx + 4'd1;
                        end else if(sd_byt_idx == 4'd10) begin
                            sd_is_sdhc <= sd_r7_ocr[22];
                            sd_byt_idx <= 4'd0;
                            sd_retry_ctr <= 16'd0;
                            state <= S_READ_CMD;
                        end else if(sd_retry_ctr > 16'd500)begin
                            state <= S_ERROR;
                        end else begin
                            sd_retry_ctr <= sd_retry_ctr + 16'd1;
                        end
                    end

                    S_READ_CMD: if(sd_byt_idx >= 4'd6) begin
                        if(rx_byte == 8'h00) begin
                            sd_retry_ctr <= 16'd0;
                            state <= S_WAIT;
                        end else if(sd_retry_ctr > 16'd2000)begin
                            state <= S_ERROR;
                        end else begin
                            sd_retry_ctr <= sd_retry_ctr + 16'd1;
                        end
                    end

                    S_WAIT: begin
                        if(rx_byte == 8'hFE) begin
                            sd_data_ctr <= 10'd0;
                            state <= S_READ_DAT;
                        end else if(sd_retry_ctr > 16'd10000)begin
                            state <= S_ERROR;
                        end else begin
                            sd_retry_ctr <= sd_retry_ctr + 16'd1;
                        end
                    end

                    S_READ_DAT: begin
                        buf_wr_en <= 1'b1;
                        if(sd_data_ctr == 10'd511)begin
                            sd_data_ctr <= 10'd0;
                            state <= S_READ_CRC;
                        end else begin
                            sd_data_ctr <= sd_data_ctr + 10'd1;
                        end
                    end

                    S_READ_CRC: begin
                        if(sd_data_ctr == 10'd1) begin
                            state <= S_NXT_SEC;
                        end else begin
                            sd_data_ctr <= sd_data_ctr + 10'd1;
                        end
                    end

                    S_NXT_SEC: begin
                        sd_byt_idx <= 4'd0;
                        sd_retry_ctr <= 16'd0;
                        if(!sd_sec_in_chunk)begin
                            sd_sec_in_chunk <= 1'b1;
                            state <= S_READ_CMD;
                        end else if(sd_band_idx < 2'd2)begin
                            sd_sec_in_chunk <= 1'b0;
                            sd_band_idx <= sd_band_idx + 2'd1;
                            state <= S_READ_CMD;
                        end else begin
                            drain_ctr <= 11'd0;
                            state <= S_DRAIN;
                        end
                    end
                endcase
            end
        end
    end
endmodule