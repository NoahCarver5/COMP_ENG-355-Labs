library ieee;
use ieee.std_logic_1164.all;

entity whac_system is
    port (
        clk_50       : in    std_logic;
        reset_n      : in    std_logic;
        keys_n       : in    std_logic_vector(3 downto 0);

        hex0         : out   std_logic_vector(6 downto 0);
        hex1         : out   std_logic_vector(6 downto 0);
        hex2         : out   std_logic_vector(6 downto 0);
        hex3         : out   std_logic_vector(6 downto 0);

        hdmi_tx_clk  : out   std_logic;
        hdmi_tx_d    : out   std_logic_vector(23 downto 0);
        hdmi_tx_hs   : out   std_logic;
        hdmi_tx_vs   : out   std_logic;
        hdmi_tx_de   : out   std_logic;
        hdmi_tx_int  : in    std_logic;
        hdmi_i2c_scl : out   std_logic;
        hdmi_i2c_sda : inout std_logic
    );
end entity whac_system;

architecture rtl of whac_system is
begin

    u_whac_processor : entity work.whac_processor
        generic map (
            CLK_FREQUENCY  => 50_000_000,
            TICK_LENGTH    => 50_000_000 / 5,
            DEBOUNCE_TICKS => 2**19
        )
        port map (
            clk         => clk_50,
            rst         => not reset_n,
            key         => keys_n,
            hex0        => hex0,
            hex1        => hex1,
            hex2        => hex2,
            hex3        => hex3,
            hdmi_tx_clk => hdmi_tx_clk,
            hdmi_tx_d   => hdmi_tx_d,
            hdmi_tx_hs  => hdmi_tx_hs,
            hdmi_tx_vs  => hdmi_tx_vs,
            hdmi_tx_de  => hdmi_tx_de,
            hdmi_tx_int => hdmi_tx_int,
            i2c_scl     => hdmi_i2c_scl,
            i2c_sda     => hdmi_i2c_sda
        );

end architecture rtl;