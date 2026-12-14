module DVI_timings(In_px_clk, In_rst, out_rd_x, out_rd_y,out_hsync,out_vsync,out_de);
    input logic In_px_clk, In_rst;
    
    output logic [9:0] out_rd_x;
    output logic [9:0] out_rd_y;
    output logic out_hsync, out_vsync;
    output logic out_de;
    
// 640x480 VESA params ======================
    localparam int H_ACTIVE = 640;    
    localparam int H_FP = 16;    
    localparam int H_SYNC = 96;    
    localparam int H_BP = 48;    
    localparam int H_TOTAL = H_ACTIVE + H_FP + H_SYNC + H_BP; // 800
    
    localparam int V_ACTIVE = 480;    
    localparam int V_FP =   10;    
    localparam int V_SYNC = 2;    
    localparam int V_BP =   33;    
    localparam int V_TOTAL = V_ACTIVE + V_FP + V_SYNC + V_BP; // 525    
// 640x480 VESA params [END] ================
    logic [9:0] h_ctr;
    logic [9:0] v_ctr;
    
    always_ff @(posedge In_px_clk, posedge In_rst)begin 
        if(In_rst)begin
            h_ctr <= 10'd0;
            v_ctr <= 10'd0;
        end else if(h_ctr == H_TOTAL-1)begin
            h_ctr <= 10'd0;
            v_ctr <= (v_ctr == V_TOTAL -1) ? 10'd0: (v_ctr + 10'd1);
        end else begin
            h_ctr <= h_ctr + 10'd1;
        end
    end
    
    assign out_rd_x = (h_ctr < H_ACTIVE) ? h_ctr : 10'd0;
    assign out_rd_y = (v_ctr < V_ACTIVE) ? v_ctr : 10'd0;
    
    // CLK cycle differential
    always_ff @(posedge In_px_clk, posedge In_rst)begin
        if(In_rst)begin
            out_hsync <= 1'b1;
            out_vsync <= 1'b1;
            out_de <= 1'b0;
        end else begin
            out_hsync <= ~((h_ctr >= (H_ACTIVE + H_FP)) && (h_ctr < (H_ACTIVE + H_FP + H_SYNC)));
            out_vsync <= ~((v_ctr >= (V_ACTIVE + V_FP)) && (v_ctr < (V_ACTIVE + V_FP + V_SYNC)));
            out_de <= (h_ctr < H_ACTIVE) && (v_ctr < V_ACTIVE);
        end
    end
endmodule
