create_clock -name clk27 -period 37.037 -waveform {0 18.518} [get_ports {In_clk27}]

// ============================================================================
// Generated DVI Clocks (27 MHz * 14 / 3 = 126 MHz; 126 MHz / 5 = 25.2 MHz)
// ============================================================================
create_generated_clock -name tmds_clk5 -source [get_ports {In_clk27}] -master_clock clk27 -divide_by 3 -multiply_by 14 [get_pins {u_dvi/u_pll/CLKOUT}]

create_generated_clock -name px_clk -source [get_pins {u_dvi/u_pll/CLKOUT}] -master_clock tmds_clk5 -divide_by 5 [get_pins {u_dvi/u_clkdiv/CLKOUT}]

// ============================================================================
// Asynchronous Clock Domain Crossing (27 MHz Write vs 25.2 MHz DVI Scanout)
// ============================================================================
set_clock_groups -asynchronous -group [get_clocks {clk27}] -group [get_clocks {tmds_clk5 px_clk}]

// ============================================================================
// False Paths for Asynchronous Board Buttons, Status LEDs, and Slow SPI I/O
// ============================================================================
set_false_path -from [get_ports {In_rst In_test_pat MISO}]
set_false_path -to   [get_ports {led_status[*] SCLK MOSI CS_N}]