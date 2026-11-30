library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.whac_pkg.all;

entity whac_processor is
    generic (
        CLK_FREQUENCY  : natural := 100_000_000;
        DEBOUNCE_TICKS : natural := 2**20
    );
    port (
        clk         : in    std_logic; -- 100 MHz from VIDEO_PLL
        rst         : in    std_logic; -- Active-high reset

        -- User inputs
        key         : in    std_logic_vector(3 downto 0);

        -- 7-Segment Displays (active-low on DE25-Standard)
        hex0        : out   std_logic_vector(6 downto 0);
        hex1        : out   std_logic_vector(6 downto 0);
        hex2        : out   std_logic_vector(6 downto 0);
        hex3        : out   std_logic_vector(6 downto 0);

        -- HDMI TX & I2C pins
        hdmi_tx_clk : out   std_logic;
        hdmi_tx_d   : out   std_logic_vector(23 downto 0);
        hdmi_tx_hs  : out   std_logic;
        hdmi_tx_vs  : out   std_logic;
        hdmi_tx_de  : out   std_logic;
        hdmi_tx_int : in    std_logic;
        i2c_scl     : out   std_logic;
        i2c_sda     : inout std_logic
    );
end entity whac_processor;

architecture rtl of whac_processor is

    -- Game & Input Signals
    signal hand        : hand_t;
    signal game_state  : game_state_t;
    signal mole_state  : mole_state_array_t;
    signal score       : bcd_pair_t;
    signal time_left   : bcd_pair_t;

    -- Video Handshake & Raster Coordinates
    signal frame_sync  : std_logic;
    signal pixel_req   : std_logic;
    signal pixel_x     : unsigned(9 downto 0);
    signal pixel_y     : unsigned(8 downto 0);
    signal pixel_rgb   : std_logic_vector(23 downto 0);
    signal pixel_valid : std_logic;

    -- Sprite ROM Interface
    signal sprite_addr : std_logic_vector(12 downto 0);
    signal sprite_data : std_logic_vector(23 downto 0);

begin

    ----------------------------------------------------------------------
    -- 1. Button Input (Debounce + Edge Detect + Cursor Position)
    ----------------------------------------------------------------------
    u_button_input : entity work.button_input
        generic map (
            DEBOUNCE_TICKS => DEBOUNCE_TICKS
        )
        port map (
            clk  => clk,
            rst  => rst,
            key  => key,
            hand => hand
        );

    ----------------------------------------------------------------------
    -- 2. Game Logic (FSM, Mole Spawning/Aging, Score & Timer)
    ----------------------------------------------------------------------
    u_game_logic : entity work.game_logic
        generic map (
            CLK_FREQUENCY => CLK_FREQUENCY,
            TICK_LENGTH   => CLK_FREQUENCY / 5 -- 0.2 s per tick
        )
        port map (
            clk              => clk,
            rst              => rst,
            hand             => hand,
            game_state       => game_state,
            mole_state_array => mole_state,
            score            => score,
            time_left        => time_left
        );

    ----------------------------------------------------------------------
    -- 3. Active-Pixel Coordinate Tracker (640x480)
    ----------------------------------------------------------------------
    coord_tracker : process(clk, rst)
    begin
        if rst = '1' then
            pixel_x <= (others => '0');
            pixel_y <= (others => '0');
        elsif rising_edge(clk) then
            if frame_sync = '1' then
                pixel_x <= (others => '0');
                pixel_y <= (others => '0');
            elsif pixel_req = '1' then
                if pixel_x = 639 then
                    pixel_x <= (others => '0');
                    if pixel_y = 479 then
                        pixel_y <= (others => '0');
                    else
                        pixel_y <= pixel_y + 1;
                    end if;
                else
                    pixel_x <= pixel_x + 1;
                end if;
            end if;
        end if;
    end process coord_tracker;

    ----------------------------------------------------------------------
    -- 4. Sprite ROM (M20K BRAM initialized from sprites.mif)
    ----------------------------------------------------------------------
    u_sprite_rom : entity work.sprite_rom
        generic map (
            INIT_FILE => "sprites.mif"
        )
        port map (
            clk  => clk,
            addr => sprite_addr,
            data => sprite_data
        );

    ----------------------------------------------------------------------
    -- 5. Per-Pixel Layer Compositor
    ----------------------------------------------------------------------
    u_renderer : entity work.renderer
        port map (
            clk         => clk,
            pixel_req   => pixel_req,
            pixel_x     => pixel_x,
            pixel_y     => pixel_y,
            game_state  => game_state,
            mole_state  => mole_state,
            hand        => hand,
            score       => score,
            time_left   => time_left,
            sprite_addr => sprite_addr,
            sprite_data => sprite_data,
            pixel_rgb   => pixel_rgb,
            pixel_valid => pixel_valid
        );

    ----------------------------------------------------------------------
    -- 6. HDMI Timing & ADV7513 Transmitter Controller
    ----------------------------------------------------------------------
    u_hdmi : entity work.hdmi
        generic map (
            CLK_FREQUENCY => CLK_FREQUENCY,
            PIX_DIV       => 4
        )
        port map (
            clock       => clk,
            reset       => rst,
            frame_sync  => frame_sync,
            pixel_req   => pixel_req,
            pixel       => pixel_rgb,
            hdmi_tx_clk => hdmi_tx_clk,
            hdmi_tx_d   => hdmi_tx_d,
            hdmi_tx_hs  => hdmi_tx_hs,
            hdmi_tx_vs  => hdmi_tx_vs,
            hdmi_tx_de  => hdmi_tx_de,
            hdmi_tx_int => hdmi_tx_int,
            i2c_scl     => i2c_scl,
            i2c_sda     => i2c_sda
        );

    ----------------------------------------------------------------------
    -- 7. Onboard 7-Segment Displays (Reusing Lab 5's digit_display)
    ----------------------------------------------------------------------
    -- Score on HEX1 (tens) & HEX0 (ones)
    u_hex0 : entity work.digit_display
        port map (clock => clk, reset => rst, din => std_logic_vector(score(0)), seg => hex0);

    u_hex1 : entity work.digit_display
        port map (clock => clk, reset => rst, din => std_logic_vector(score(1)), seg => hex1);

    -- Time Left on HEX3 (tens) & HEX2 (ones)
    u_hex2 : entity work.digit_display
        port map (clock => clk, reset => rst, din => std_logic_vector(time_left(0)), seg => hex2);

    u_hex3 : entity work.digit_display
        port map (clock => clk, reset => rst, din => std_logic_vector(time_left(1)), seg => hex3);

end architecture rtl;