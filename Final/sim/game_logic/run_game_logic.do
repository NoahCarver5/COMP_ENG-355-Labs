# Create work library if it does not exist
if {[file exists work]} {
    vdel -lib work -all
}
vlib work

# Compile package and DUT from the vhdl folder
vcom -2008 ../../vhdl/whac_pkg.vhd
vcom -2008 ../../vhdl/game_logic.vhd

# Compile testbench from the current sim/game_logic folder
vcom -2008 game_logic_tb.vhd

# Start simulation
vsim -voptargs=+acc work.game_logic_tb

# Add useful signals to the waveform viewer
add wave -divider "Top-Level Ports"
add wave -color "Yellow"   /game_logic_tb/clk
add wave -color "Red"      /game_logic_tb/rst
add wave -radix unsigned   /game_logic_tb/hand.hole_idx
add wave -color "Cyan"     /game_logic_tb/hand.strike

add wave -divider "DUT Outputs"
add wave                   /game_logic_tb/game_state
add wave                   /game_logic_tb/mole_state_array
add wave -radix unsigned   /game_logic_tb/score
add wave -radix unsigned   /game_logic_tb/time_left

add wave -divider "Internal State"
add wave -radix unsigned   /game_logic_tb/dut/tick_cnt
add wave -radix unsigned   /game_logic_tb/dut/second_cnt
add wave -radix binary     /game_logic_tb/dut/hole_lfsr
add wave -radix binary     /game_logic_tb/dut/time_lfsr
add wave -radix unsigned   /game_logic_tb/dut/moles_active

# Run until completion and zoom out waveform
run -all
wave zoom full
