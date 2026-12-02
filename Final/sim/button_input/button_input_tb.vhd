library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use ieee.std_logic_textio.all;
use work.whac_pkg.all;

entity button_input_tb is
end entity button_input_tb;

architecture sim of button_input_tb is

    constant CLK_PERIOD     : time    := 10 ns;
    constant DEBOUNCE_TICKS : natural := 8; -- Matches Python model

    signal clk      : std_logic := '0';
    signal rst      : std_logic := '1';
    signal key      : std_logic_vector(3 downto 0) := (others => '1');
    signal hand     : hand_t;
    signal sim_done : boolean := false;

begin

    -- Clock generator
    clk <= not clk after CLK_PERIOD / 2 when not sim_done else '0';

    -- Device Under Test
    dut : entity work.button_input
        generic map (
            DEBOUNCE_TICKS => DEBOUNCE_TICKS
        )
        port map (
            clk  => clk,
            rst  => rst,
            key  => key,
            hand => hand
        );

    -- Stimulus and Verification Process
    verify_proc : process
        file vec_file       : text open read_mode is "button_input_vectors.txt";
        variable line_buf   : line;
        variable v_rst      : std_logic;
        variable v_key      : std_logic_vector(3 downto 0);
        variable v_exp_hole : integer;
        variable v_exp_strk : std_logic;
        variable cycle_num  : natural := 0;
        variable err_count  : natural := 0;
    begin
        -- Align with first rising edge
        wait until rising_edge(clk);

        while not endfile(vec_file) loop
            readline(vec_file, line_buf);
            read(line_buf, v_rst);
            read(line_buf, v_key);
            read(line_buf, v_exp_hole);
            read(line_buf, v_exp_strk);

            -- Apply inputs 1 ns after rising edge (simulates real setup time)
            wait for 1 ns;
            rst <= v_rst;
            key <= v_key;

            -- Advance to the rising edge where DUT samples these inputs
            wait until rising_edge(clk);
            -- Wait 1 ns for DUT output registers to settle after the clock edge
            wait for 1 ns;

            cycle_num := cycle_num + 1;

            -- Compare DUT outputs against Python golden model
            if to_integer(hand.hole_idx) /= v_exp_hole then
                report "MISMATCH at cycle " & integer'image(cycle_num) &
                       " | hole_idx: got " & integer'image(to_integer(hand.hole_idx)) &
                       ", expected " & integer'image(v_exp_hole)
                    severity error;
                err_count := err_count + 1;
            end if;

            if hand.strike /= v_exp_strk then
                report "MISMATCH at cycle " & integer'image(cycle_num) &
                       " | strike: got " & std_logic'image(hand.strike) &
                       ", expected " & std_logic'image(v_exp_strk)
                    severity error;
                err_count := err_count + 1;
            end if;
        end loop;

        file_close(vec_file);

        if err_count = 0 then
            report "SUCCESS: All " & integer'image(cycle_num) &
                   " cycles matched the Python golden model!" severity note;
        else
            report "FAILURE: Found " & integer'image(err_count) &
                   " mismatches across " & integer'image(cycle_num) & " cycles."
                severity failure;
        end if;

        sim_done <= true;
        wait;
    end process verify_proc;

end architecture sim;