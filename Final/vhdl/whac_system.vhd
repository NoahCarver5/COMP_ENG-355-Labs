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

    component VIDEO_PLL is
        port (
            refclk   : in  std_logic := '0';
            rst      : in  std_logic := '0';
            outclk_0 : out std_logic; -- 20 MHz (unused unless D8M camera added)
            outclk_1 : out std_logic; -- 100 MHz system clock
            locked   : out std_logic
        );
    end component VIDEO_PLL;

    signal clk_100    : std_logic;
    signal pll_locked : std_logic;
    signal sys_rst    : std_logic;

begin

    u_pll : component VIDEO_PLL
        port map (
            refclk   => clk_50,
            rst      => not reset_n,
            outclk_0 => open,
            outclk_1 => clk_100,
            locked   => pll_locked
        );

    -- Hold system in reset until button is released AND PLL has locked
    sys_rst <= (not reset_n) or (not pll_locked);

    u_whac_processor : entity work.whac_processor
        port map (
            clk         => clk_100,
            rst         => sys_rst,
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