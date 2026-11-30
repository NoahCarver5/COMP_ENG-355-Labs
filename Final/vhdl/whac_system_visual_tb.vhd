library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use std.env.all;
use work.whac_pkg.all;

entity whac_system_visual_tb is
end entity whac_system_visual_tb;

architecture behavioral of whac_system_visual_tb is

    constant IMG_W          : natural := 640;
    constant IMG_H          : natural := 480;
    constant N_PIXELS       : natural := IMG_W * IMG_H;
    constant SYS_PERIOD     : time    := 10 ns;          -- 100 MHz
    constant DEBOUNCE_TICKS : natural := 2**5;           -- Fast debounce (32 clocks)
    constant SIM_CLK_FREQ   : natural := 5_000_000;      -- 1 game sec = 5M clocks (1 HDMI frame = 0.42s)
    constant SIM_TICK_LEN   : natural := 1_000_000;      -- 5 ticks per second (matches 100M / 20M ratio)

    type frame_t is array (0 to N_PIXELS - 1) of std_logic_vector(23 downto 0);
    type char_file_t is file of character;

    procedure put_le (file f              : char_file_t;
                      constant value      : in natural;
                      constant byte_count : in positive) is
        variable t : natural := value;
    begin
        for i in 1 to byte_count loop
            write(f, character'val(t mod 256));
            t := t / 256;
        end loop;
    end procedure put_le;

    procedure write_bmp (constant file_name : in string;
                         variable img       : in frame_t) is
        file f          : char_file_t;
        variable status : file_open_status;
        variable p      : std_logic_vector(23 downto 0);
        constant ROW_BYTES  : natural := IMG_W * 3;
        constant IMAGE_SIZE : natural := ROW_BYTES * IMG_H;
        constant FILE_SIZE  : natural := 54 + IMAGE_SIZE;
    begin
        file_open(status, f, file_name, write_mode);
        assert status = open_ok
            report "Could not open output image: " & file_name
            severity failure;

        -- BMP File Header (14 bytes)
        write(f, character'('B'));
        write(f, character'('M'));
        put_le(f, FILE_SIZE, 4);
        put_le(f, 0, 2);
        put_le(f, 0, 2);
        put_le(f, 54, 4);

        -- BMP Info Header (40 bytes)
        put_le(f, 40, 4);
        put_le(f, IMG_W, 4);
        put_le(f, IMG_H, 4);
        put_le(f, 1, 2);
        put_le(f, 24, 2);
        put_le(f, 0, 4);
        put_le(f, IMAGE_SIZE, 4);
        put_le(f, 2835, 4);
        put_le(f, 2835, 4);
        put_le(f, 0, 4);
        put_le(f, 0, 4);

        -- Pixel data (bottom-up, B G R)
        for y in IMG_H - 1 downto 0 loop
            for x in 0 to IMG_W - 1 loop
                p := img(y * IMG_W + x);
                write(f, character'val(to_integer(unsigned(p( 7 downto  0)))));
                write(f, character'val(to_integer(unsigned(p(15 downto  8)))));
                write(f, character'val(to_integer(unsigned(p(23 downto 16)))));
            end loop;
        end loop;

        file_close(f);
        report "Wrote screenshot: " & file_name severity note;
    end procedure write_bmp;

    -- DUT Signals
    signal clk         : std_logic := '0';
    signal rst         : std_logic := '1';
    signal key         : std_logic_vector(3 downto 0) := (others => '1');
    signal hex0        : std_logic_vector(6 downto 0);
    signal hex1        : std_logic_vector(6 downto 0);
    signal hex2        : std_logic_vector(6 downto 0);
    signal hex3        : std_logic_vector(6 downto 0);
    signal hdmi_tx_clk : std_logic;
    signal hdmi_tx_d   : std_logic_vector(23 downto 0);
    signal hdmi_tx_hs  : std_logic;
    signal hdmi_tx_vs  : std_logic;
    signal hdmi_tx_de  : std_logic;
    signal hdmi_tx_int : std_logic := '1';
    signal i2c_scl     : std_logic;
    signal i2c_sda     : std_logic;

    -- Helper: press and release a button cleanly past debounce
    procedure press_key(signal clk : in std_logic;
                        signal k   : out std_logic_vector(3 downto 0);
                        idx        : in natural) is
    begin
        k      <= (others => '1');
        k(idx) <= '0';
        for i in 0 to DEBOUNCE_TICKS + 6 loop
            wait until rising_edge(clk);
        end loop;
        k <= (others => '1');
        for i in 0 to 10 loop
            wait until rising_edge(clk);
        end loop;
    end procedure;

    -- Helper: capture one full 640x480 HDMI frame from hdmi_tx_d
    procedure capture_hdmi_frame(signal tx_clk : in std_logic;
                                 signal tx_vs  : in std_logic;
                                 signal tx_de  : in std_logic;
                                 signal tx_d   : in std_logic_vector(23 downto 0);
                                 variable img  : out frame_t) is
    begin
        -- Wait for start of a new frame (vsync active-low pulse)
        wait until tx_vs = '0';
        wait until tx_vs = '1';

        -- Capture 640 x 480 active pixels on rising edges of hdmi_tx_clk
        for p in 0 to N_PIXELS - 1 loop
            loop
                wait until rising_edge(tx_clk);
                exit when tx_de = '1';
            end loop;
            img(p) := tx_d;
        end loop;
    end procedure;

begin

    clk     <= not clk after SYS_PERIOD / 2;
    i2c_sda <= 'H';

    dut : entity work.whac_processor
        generic map (
            CLK_FREQUENCY  => SIM_CLK_FREQ,
            TICK_LENGTH    => SIM_TICK_LEN,
            DEBOUNCE_TICKS => DEBOUNCE_TICKS
        )
        port map (
            clk         => clk,
            rst         => rst,
            key         => key,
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
            i2c_scl     => i2c_scl,
            i2c_sda     => i2c_sda
        );

    main_test : process
        variable frame_buf   : frame_t;
        variable target_hole : integer := -1;
        -- VHDL-2008 hierarchical references to inspect internal game state
        alias dut_moles is <<signal dut.mole_state : mole_state_array_t>>;
        alias dut_state is <<signal dut.game_state : game_state_t>>;
        alias dut_score is <<signal dut.score      : bcd_pair_t>>;
    begin
        -- 1. Reset pulse
        rst <= '1';
        wait for 10 * SYS_PERIOD;
        rst <= '0';
        wait until rising_edge(clk);

        -- 2. Capture Frame 0: IDLE screen ("PRESS START" banner)
        capture_hdmi_frame(hdmi_tx_clk, hdmi_tx_vs, hdmi_tx_de, hdmi_tx_d, frame_buf);
        write_bmp("frame_0_idle.bmp", frame_buf);

        -- 3. Press KEY0 (Strike) to start game (IDLE -> PLAY)
        press_key(clk, key, 0);
        assert dut_state = PLAY
            report "FAIL: Pressing KEY0 did not start PLAY state!"
            severity failure;

        -- 4. Wait for at least one mole to spawn (spawns at 5,000,000 clocks)
        for tries in 1 to 6_000_000 loop
            wait until rising_edge(clk);
            for h in 0 to 5 loop
                if dut_moles(h) = VISIBLE then
                    target_hole := h;
                end if;
            end loop;
            exit when target_hole /= -1;
        end loop;
        assert target_hole /= -1
            report "FAIL: No mole spawned!"
            severity failure;
        report "Mole spawned at hole " & integer'image(target_hole) severity note;

        -- 5. Capture Frame 1: PLAY screen with a live mole
        capture_hdmi_frame(hdmi_tx_clk, hdmi_tx_vs, hdmi_tx_de, hdmi_tx_d, frame_buf);
        write_bmp("frame_1_mole.bmp", frame_buf);

        -- 6. Move hammer right (KEY2) from hole 0 to target_hole, then Strike (KEY0)
        for step in 1 to target_hole loop
            press_key(clk, key, 2);
        end loop;
        assert dut_moles(target_hole) = VISIBLE
            report "FAIL: Mole hid before strike landed!"
            severity failure;
        press_key(clk, key, 0);
        assert (dut_moles(target_hole) = HIDDEN) and (dut_score(0) = to_unsigned(1, 4))
            report "FAIL: Strike did not hit the mole or increment score!"
            severity failure;
        report "HIT CONFIRMED at hole " & integer'image(target_hole) & "! Score = 01" severity note;

        -- 7. Immediately capture Frame 2: Strike flash after hit
        capture_hdmi_frame(hdmi_tx_clk, hdmi_tx_vs, hdmi_tx_de, hdmi_tx_d, frame_buf);
        write_bmp("frame_2_hit.bmp", frame_buf);

        -- 8. Wait for the countdown to expire (PLAY -> GAME_OVER)
        for tries in 1 to 200_000_000 loop
            wait until rising_edge(clk);
            exit when dut_state = GAME_OVER;
        end loop;
        assert dut_state = GAME_OVER
            report "FAIL: Timer expired but game did not enter GAME_OVER state!"
            severity failure;
        report "Timer expired: entered GAME_OVER state!" severity note;

        -- 9. Capture Frame 3: GAME OVER screen banner
        capture_hdmi_frame(hdmi_tx_clk, hdmi_tx_vs, hdmi_tx_de, hdmi_tx_d, frame_buf);
        write_bmp("frame_3_gameover.bmp", frame_buf);

        report "ALL VISUAL & GAMEPLAY CHECKS PASSED! Open frame_0..3.bmp to inspect."
            severity note;
        stop;
    end process main_test;

end architecture behavioral;