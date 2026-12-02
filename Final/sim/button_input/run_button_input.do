# Create work library if it does not exist
if {[file exists work]} {
    vdel -lib work -all
}
vlib work

# Compile package and DUT from the vhdl folder
vcom -2008 ../../vhdl/whac_pkg.vhd
vcom -2008 ../../vhdl/button_input.vhd

# Compile testbench from the current sim/button_input folder
vcom -2008 button_input_tb.vhd

# Start simulation
vsim -voptargs=+acc work.button_input_tb

# Add useful signals to the waveform viewer
add wave -divider "Top-Level Ports"
add wave -color "Yellow"  /button_input_tb/clk
add wave -color "Red"     /button_input_tb/rst
add wave -radix binary    /button_input_tb/key
add wave -radix unsigned  /button_input_tb/hand.hole_idx
add wave -color "Cyan"    /button_input_tb/hand.strike

add wave -divider "Internal DUT Pipeline"
add wave -radix binary    /button_input_tb/dut/key_s2
add wave -radix binary    /button_input_tb/dut/key_clean
add wave -radix unsigned  /button_input_tb/dut/cnt

# Run until completion and zoom out waveform
run -all
wave zoom full