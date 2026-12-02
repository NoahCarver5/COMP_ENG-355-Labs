library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use work.whac_pkg.all;

entity game_logic_tb is
end entity game_logic_tb;

architecture sim of game_logic_tb is

    constant CLK_PERIOD  : time    := 10 ns;
    constant CLK_FREQ_TB : natural := 10;   -- matches game_logic_model.py CLK_FREQUENCY
    constant TICK_LEN_TB : natural := 2;    -- matches game_logic_model.py TICK_LENGTH

    signal clk             : std_logic := '0';
    signal rst             : std_logic := '1';
    signal hand            : hand_t    := (hole_idx => (others => '0'), strike => '0');
    signal game_state      : game_state_t;
    signal mole_state_array: mole_state_array_t;
    signal score           : bcd_pair_t;
    signal time_left       : bcd_pair_t;
    signal sim_done        : boolean := false;

begin

    clk <= not clk after CLK_PERIOD / 2 when not sim_done else '0';

    dut : entity work.game_logic
        generic map (
            CLK_FREQUENCY => CLK_FREQ_TB,
            TICK_LENGTH   => TICK_LEN_TB
        )
        port map (
            clk              => clk,
            rst              => rst,
            hand             => hand,
            game_state       => game_state,
            mole_state_array => mole_state_array,
            score            => score,
            time_left        => time_left
        );

    verify_proc : process
        file vec_file : text open read_mode is "game_logic_vectors.txt";
        variable line_buf              : line;
        variable v_rst, v_hidx, v_strk : integer;
        variable v_egs                 : integer;
        variable v_em0, v_em1, v_em2   : integer;
        variable v_em3, v_em4, v_em5   : integer;
        variable v_est, v_eso          : integer;
        variable v_ett, v_eto          : integer;
        variable cycle_num             : natural := 0;
        variable err_count             : natural := 0;

        procedure check_int(
            got      : integer;
            expected : integer;
            name     : string
        ) is begin
            if got /= expected then
                report "MISMATCH at cycle " & integer'image(cycle_num) &
                       " | " & name & ": got " & integer'image(got) &
                       ", expected " & integer'image(expected)
                    severity error;
                err_count := err_count + 1;
            end if;
        end procedure;

    begin
        wait until rising_edge(clk);

        while not endfile(vec_file) loop
            readline(vec_file, line_buf);
            read(line_buf, v_rst);
            read(line_buf, v_hidx);
            read(line_buf, v_strk);
            read(line_buf, v_egs);
            read(line_buf, v_em0);
            read(line_buf, v_em1);
            read(line_buf, v_em2);
            read(line_buf, v_em3);
            read(line_buf, v_em4);
            read(line_buf, v_em5);
            read(line_buf, v_est);
            read(line_buf, v_eso);
            read(line_buf, v_ett);
            read(line_buf, v_eto);

            wait for 1 ns;
            if v_rst = 1 then rst <= '1'; else rst <= '0'; end if;
            hand.hole_idx <= to_unsigned(v_hidx, 3);
            if v_strk = 1 then hand.strike <= '1'; else hand.strike <= '0'; end if;

            wait until rising_edge(clk);
            wait for 1 ns;
            cycle_num := cycle_num + 1;

            check_int(game_state_t'pos(game_state), v_egs, "game_state");

            check_int(mole_state_t'pos(mole_state_array(0)), v_em0, "mole[0]");
            check_int(mole_state_t'pos(mole_state_array(1)), v_em1, "mole[1]");
            check_int(mole_state_t'pos(mole_state_array(2)), v_em2, "mole[2]");
            check_int(mole_state_t'pos(mole_state_array(3)), v_em3, "mole[3]");
            check_int(mole_state_t'pos(mole_state_array(4)), v_em4, "mole[4]");
            check_int(mole_state_t'pos(mole_state_array(5)), v_em5, "mole[5]");

            check_int(to_integer(score(1)), v_est, "score_tens");
            check_int(to_integer(score(0)), v_eso, "score_ones");
            check_int(to_integer(time_left(1)), v_ett, "time_tens");
            check_int(to_integer(time_left(0)), v_eto, "time_ones");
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
