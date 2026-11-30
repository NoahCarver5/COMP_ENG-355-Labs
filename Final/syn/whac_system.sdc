#**************************************************************
# Create Clock
#**************************************************************
# 50 MHz board oscillator (drives the entire design directly)
create_clock -period "50MHz" [get_ports clk_50]

#**************************************************************
# Set Clock Uncertainty
#**************************************************************
derive_clock_uncertainty

#**************************************************************
# Set False Path
#**************************************************************
# Pushbuttons: asynchronous, human-speed inputs
set_false_path -from [get_ports {reset_n keys_n[*]}]

# Seven-segment digits: Score (HEX1:HEX0) and Timer (HEX3:HEX2)
set_false_path -to [get_ports {hex0[*] hex1[*] hex2[*] hex3[*]}]

# HDMI TX: hdmi_tx_clk is a register output divided down from
# clk_50 alongside the data it latches, so clock and data stay aligned
set_false_path -to [get_ports {hdmi_tx_clk hdmi_tx_d[*] hdmi_tx_hs hdmi_tx_vs hdmi_tx_de}]

# HDMI transmitter interrupt and I2C bus (~100 kHz)
set_false_path -from [get_ports {hdmi_tx_int hdmi_i2c_sda}]
set_false_path -to   [get_ports {hdmi_i2c_scl hdmi_i2c_sda}]