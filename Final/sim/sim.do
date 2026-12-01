vlib work

vcom -2008 ../vhdl/whac_pkg.vhd
vcom -2008 ../vhdl/hex_display.vhd
vcom -2008 ../vhdl/button_input.vhd
vcom -2008 ../vhdl/game_logic.vhd
vcom -2008 ../vhdl/sprite_rom.vhd
vcom -2008 ../vhdl/renderer.vhd
vcom -2008 ../vhdl/hdmi.vhd
vcom -2008 ../vhdl/whac_processor.vhd
vcom -2008 ../vhdl/whac_system_visual_tb.vhd

vsim -voptargs=+acc whac_system_visual_tb

add wave -group "TESTBENCH" sim:/whac_system_visual_tb/*
add wave -group "WHAC PROCESSOR" sim:/whac_system_visual_tb/dut/*
add wave -group "BUTTON INPUT" sim:/whac_system_visual_tb/dut/u_button_input/*
add wave -group "GAME LOGIC" sim:/whac_system_visual_tb/dut/u_game_logic/*
add wave -group "RENDERER" sim:/whac_system_visual_tb/dut/u_renderer/*

run -all