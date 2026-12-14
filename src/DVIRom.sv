module DVIRom#(
    parameter int IMG_W = 640,
    parameter int IMG_H = 480,
    parameter int IMG_SEC = IMG_H/3,
    parameter bit SIGNED_OF = 1'b1
)
(
    In_clk, In_rd_clk, In_enb, In_value_a, In_value_b, In_value_c, In_x, In_y, In_rd_x, In_rd_y, out_px
);
    input logic In_clk;
    input logic In_enb;
    input logic signed [19:0] In_value_a;
    input logic signed [19:0] In_value_b;
    input logic signed [19:0] In_value_c;
    input logic [$clog2(IMG_W)-1:0] In_x;
    input logic [$clog2(IMG_H)-1:0] In_y;
    
    //DVI Read and write
    input logic In_rd_clk;
    input logic [9:0] In_rd_x;
    input logic [9:0] In_rd_y;
    
    output logic [7:0] out_px;
    
    localparam int BANK = IMG_W * IMG_SEC;
    logic [1:0] rom_a [0:BANK-1];
    logic [1:0] rom_b [0:BANK-1];
    logic [1:0] rom_c [0:BANK-1];
    
    // Clamp for 34BSRAM slots
//    function automatic logic [1:0] quantize_px(input logic signed [19:0] val);
//        logic signed [7:0] clamped;
//        logic [7:0] shifted;
//        if (val > 20'sd127) clamped = 8'sd127;
//        else if (val < -20'sd128) clamped = -8'sd128;
//        else clamped = val[7:0];
//        shifted = SIGNED_OF ? (clamped ^ 8'h80) : clamped;
//        return shifted[7:6];
//    endfunction
    
    function automatic logic [1:0] quantize_px(input logic signed [19:0] val);
        return val[7:6];
    endfunction
    
    logic [16:0] wr_addr;
    assign wr_addr = (In_y * IMG_W) + In_x;
    
    always_ff @(posedge In_clk) begin
        if(In_enb && In_y < IMG_SEC)begin
            rom_a [wr_addr] <= quantize_px(In_value_a);
            rom_b [wr_addr] <= quantize_px(In_value_b);
            rom_c [wr_addr] <= quantize_px(In_value_c);
        end
    end
    
    // DVI Scanout
    logic [16:0] addr_a, addr_b, addr_c;
    logic signed [1:0] raw_px;
    
    assign addr_a = (In_rd_y*IMG_W) + In_rd_x;
    assign addr_b = ((In_rd_y - IMG_SEC)*IMG_W) + In_rd_x;
    assign addr_c = ((In_rd_y - IMG_SEC*2)*IMG_W) + In_rd_x;
    
    always_ff @(posedge In_rd_clk)begin
        if(In_rd_y < IMG_SEC) raw_px <= rom_a[addr_a];
        else if (In_rd_y < IMG_SEC*2) raw_px <= rom_b[addr_b];
        else raw_px <= rom_c[addr_c];
    end
    
    assign out_px = {4{raw_px}};
endmodule

module DVIRom_exp #(
    parameter int IMG_W = 640,
    parameter int IMG_H = 480,
    parameter int IMG_SEC = IMG_H/3,
    parameter bit SIGNED_OF = 1'b1
)(
    input  logic                     In_clk,
    input  logic                     In_rd_clk,
    input  logic                     In_test_pat,
    input  logic                     In_enb,
    input  logic signed [19:0]       In_value_a,
    input  logic signed [19:0]       In_value_b,
    input  logic signed [19:0]       In_value_c,
    input  logic [$clog2(IMG_W)-1:0] In_x,
    input  logic [$clog2(IMG_H)-1:0] In_y,
    input  logic [9:0]               In_rd_x,
    input  logic [9:0]               In_rd_y,
    output logic [7:0]               out_px
);
    localparam int BANK = IMG_W * IMG_SEC;
    logic [1:0] rom_a [0:BANK-1];
    logic [1:0] rom_b [0:BANK-1];
    logic [1:0] rom_c [0:BANK-1];

function automatic logic [1:0] quantize_px(input logic signed [19:0] val);
    logic [19:0] abs_val;
    abs_val = (val < 20'sd0) ? -val : val;
    if (abs_val < 20'd120)
        return 2'b00; //Black (8'h00)
    else if (abs_val < 20'd240)
        return 2'b01; //Dark Gray (8'h55)
    else if (abs_val < 20'd380)
        return 2'b10; //Light Gray (8'hAA)
    else
        return 2'b11; //White (8'hFF)
endfunction

localparam logic [16:0] W17   = 17'(IMG_W);
localparam logic [9:0]  SEC10 = 10'(IMG_SEC);

logic [16:0] wr_addr;
assign wr_addr = 17'(In_y) * W17 + 17'(In_x);

always_ff @(posedge In_clk) begin
    if (In_enb && In_y < SEC10) begin
        rom_a[wr_addr] <= quantize_px(In_value_a);
        rom_b[wr_addr] <= quantize_px(In_value_b);
        rom_c[wr_addr] <= quantize_px(In_value_c);
    end
end

logic [16:0] addr_a, addr_b, addr_c;
logic [1:0]  raw_px;

assign addr_a = 17'(In_rd_y) * W17 + 17'(In_rd_x);
assign addr_b = 17'(In_rd_y - SEC10) * W17 + 17'(In_rd_x);
assign addr_c = 17'(In_rd_y - (SEC10 << 1)) * W17 + 17'(In_rd_x);

    always_ff @(posedge In_rd_clk) begin
        if (In_rd_y < IMG_SEC)          raw_px <= rom_a[addr_a];
        else if (In_rd_y < IMG_SEC * 2) raw_px <= rom_b[addr_b];
        else                            raw_px <= rom_c[addr_c];
    end

    wire [7:0] test_px = (In_rd_y == 10'd0 || In_rd_y == 10'd479)
                     ? 8'hFF : {4{In_rd_x[9:8]}};

    assign out_px = In_test_pat ? test_px : {4{raw_px}};
endmodule