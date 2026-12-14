import Conv_lib::*;
module ConvProc(In_clk,In_kernel,In_img,o_res);
    input In_clk;
    input matrix_t In_kernel; 
    input matrix_t In_img;
    
    output logic [19:0] o_res;
    
    //Internal variables
    logic [1:0]     row = '0;
    logic [15:0]    p0,p1,p2;
    logic [17:0]    row_sum;
    logic [19:0]    q = '0;
    
    assign p0 = In_kernel.m[row][0]*In_img.m[row][0];
    assign p1 = In_kernel.m[row][1]*In_img.m[row][1];
    assign p2 = In_kernel.m[row][2]*In_img.m[row][2];
    
    assign row_sum = p0+p1+p2;
    
    always_ff @(posedge In_clk) begin
        if(row == 2'd2)begin
            o_res <= q + row_sum;
            q   <= '0;
            row <= '0;    
        end else begin
            q   <= q + row_sum;
            row <= row + 1'b1;
        end
    end
endmodule

module ConvProc_exp(In_clk,In_kernel,In_img,out_res);
    input In_clk;
    input smatrix_t In_kernel;
    input matrix_t In_img;
   
    output logic signed [19:0] out_res;
    logic signed [19:0] q;
   
    always_comb begin
        q = 20'sd0;
        for(int i = 0; i < 3; i=i+1)begin
            for(int j = 0; j < 3; j=j+1)begin
                q += $signed(In_kernel.m[i][j]) * $signed({1'b0,In_img.m[i][j]});  
            end
        end        
    end
    
    always_comb begin
        out_res = q;
    end 
endmodule

module ConvProc_pipelined #(
    parameter int IMG_W = 640,
    parameter int IMG_H = 480
)(
    input  logic                     In_clk,
    input  logic                     In_rst,
    input  smatrix_t                 In_kernel,
    input  matrix_t                  In_img,
    input  logic [$clog2(IMG_W)-1:0] In_x,
    input  logic [$clog2(IMG_H)-1:0] In_y,
    input  logic                     In_valid,
    output logic signed [19:0]       out_res,
    output logic [$clog2(IMG_W)-1:0] out_x,
    output logic [$clog2(IMG_H)-1:0] out_y,
    output logic                     out_valid
);
    logic signed [16:0]       prod [0:2][0:2];
    logic [$clog2(IMG_W)-1:0] x_s1;
    logic [$clog2(IMG_H)-1:0] y_s1;
    logic                     valid_s1;

    always_ff @(posedge In_clk or posedge In_rst) begin
        if (In_rst) begin
            valid_s1 <= 1'b0;
            x_s1     <= '0;
            y_s1     <= '0;
            for (int i = 0; i < 3; i++)
                for (int j = 0; j < 3; j++)
                    prod[i][j] <= 17'sd0;
        end else begin
            valid_s1 <= In_valid;
            x_s1     <= In_x;
            y_s1     <= In_y;
            for (int i = 0; i < 3; i++) begin
                for (int j = 0; j < 3; j++) begin
                    prod[i][j] <= $signed(In_kernel.m[i][j]) * $signed({1'b0, In_img.m[i][j]});
                end
            end
        end
    end

    logic signed [19:0] sum_comb;
    always_comb begin
        sum_comb = 20'sd0;
        for (int i = 0; i < 3; i++)
            for (int j = 0; j < 3; j++)
                sum_comb += prod[i][j];
    end

    always_ff @(posedge In_clk or posedge In_rst) begin
        if (In_rst) begin
            out_valid <= 1'b0;
            out_res   <= 20'sd0;
            out_x     <= '0;
            out_y     <= '0;
        end else begin
            out_valid <= valid_s1;
            out_res   <= sum_comb;
            out_x     <= x_s1;
            out_y     <= y_s1;
        end
    end
endmodule