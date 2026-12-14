module DVI_Tmds(In_px_clk, In_rst, In_data, In_ctrl, In_de, out_tmds);
// IO Definitions ===============================
    input logic In_px_clk, In_rst;
    input logic [7:0] In_data;
    input logic [1:0] In_ctrl;
    input logic In_de;
    
    output logic [9:0] out_tmds;
// IO Definitions [END] =========================

// Internal logic definition ====================
    logic [3:0] n1_d;
    logic d_xnor;
    logic [8:0] q_m;
// Internal logic definition [END] ==============
    always_comb begin
        n1_d = In_data[0]+In_data[1]+In_data[2]+In_data[3]+In_data[4]+In_data[5]+In_data[6]+In_data[7];
        d_xnor = (n1_d > 4'd4) || (n1_d == 4'd4 && In_data[0] == 1'b0);
        
        q_m[0] = In_data[0];
        for(int i = 1; i < 8; i=i+1)begin
            q_m[i] = d_xnor ? ~(q_m[i-1]^In_data[i]) : (q_m[i-1]^In_data[i]);
        end
        q_m[8] = ~d_xnor;
    end
    
    logic [3:0] n1_qm, n0_qm;
    assign n1_qm = q_m[0]+q_m[1]+q_m[2]+q_m[3]+q_m[4]+q_m[5]+q_m[6]+q_m[7];
    assign n0_qm = 4'd8 - n1_qm;
    
    logic signed [4:0] disp_ctr; 
    
    always_ff @(posedge In_px_clk, posedge In_rst) begin
        if(In_rst) begin
            disp_ctr <= 5'sd0;
            out_tmds <= 10'b11_01_01_01_00;
        end else if(!In_de)begin
            disp_ctr <= 5'sd0;
            case(In_ctrl)
                2'b00: out_tmds     <= 10'b11_01_01_01_00;
                2'b01: out_tmds     <= 10'b00_10_10_10_11;
                2'b10: out_tmds     <= 10'b01_01_01_01_00;
                default: out_tmds   <= 10'b10_10_10_10_11;
            endcase
        end else begin
            if(disp_ctr == 5'sd0 || n1_qm == n0_qm)begin
                out_tmds[9] <= ~q_m[8];
                out_tmds[8] <= q_m[8];
                out_tmds[7:0] <= q_m[8] ? q_m[7:0] : ~q_m[7:0];
                if(q_m[8] == 1'b0) disp_ctr <= disp_ctr + $signed({1'b0,n0_qm})-$signed({1'b0,n1_qm});
                else disp_ctr <= disp_ctr + $signed({1'b0,n1_qm})-$signed({1'b0,n0_qm});
            end else if (disp_ctr > 5'sd0 && n1_qm > n0_qm || disp_ctr < 5'sd0 && n0_qm > n1_qm)begin
                out_tmds[9] <= 1'b1;
                out_tmds[8] <= q_m[8];
                out_tmds[7:0] <= ~q_m[7:0];
                disp_ctr <= disp_ctr + (q_m[8] ? 5'sd2 : 5'sd0) + $signed({1'b0,n0_qm})-$signed({1'b0,n1_qm});
            end else begin
                out_tmds[9] <= 1'b0;
                out_tmds[8] <= q_m[8];
                out_tmds[7:0] <= q_m[7:0];
                disp_ctr <= disp_ctr - (q_m[8] ? 5'sd0 : 5'sd2) + $signed({1'b0,n1_qm})-$signed({1'b0,n0_qm});
            end
        end
    end
endmodule