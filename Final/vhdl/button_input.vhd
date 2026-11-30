library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.whac_pkg.all;

entity button_input is
    generic (
        DEBOUNCE_TICKS : natural := 2**20  -- ~10.5 ms @ 100 MHz
    );
    port (
        clk  : in  std_logic;
        rst  : in  std_logic;
        key  : in  std_logic_vector(3 downto 0);  -- active-low, KEY[3:0]
        hand : out hand_t
    );
end entity button_input;

architecture rtl of button_input is

    constant MAX_HOLE : natural := mole_state_array_t'length - 1;

    type cnt_array_t is array (0 to 3) of natural range 0 to DEBOUNCE_TICKS - 1;
    signal cnt       : cnt_array_t := (others => 0);

    signal key_s1    : std_logic_vector(3 downto 0) := (others => '1');
    signal key_s2    : std_logic_vector(3 downto 0) := (others => '1');
    signal key_clean : std_logic_vector(3 downto 0) := (others => '1');
    signal key_prev  : std_logic_vector(3 downto 0) := (others => '1');

    signal hole_idx  : unsigned(2 downto 0) := (others => '0');

begin

    process(clk)
        variable fall_edge : std_logic_vector(3 downto 0);
    begin
        if rising_edge(clk) then
            if rst = '1' then
                key_s1      <= (others => '1');
                key_s2      <= (others => '1');
                key_clean   <= (others => '1');
                key_prev    <= (others => '1');
                cnt         <= (others => 0);
                hole_idx    <= (others => '0');
                hand.strike <= '0';
            else
                -- 2-FF Synchronizer
                key_s1 <= key;
                key_s2 <= key_s1;

                -- Independent per-button debounce
                for i in 0 to 3 loop
                    if key_s2(i) /= key_clean(i) then
                        if cnt(i) = DEBOUNCE_TICKS - 1 then
                            key_clean(i) <= key_s2(i);
                            cnt(i)       <= 0;
                        else
                            cnt(i) <= cnt(i) + 1;
                        end if;
                    else
                        cnt(i) <= 0;
                    end if;
                end loop;

                -- Falling-edge detect (active-low press: '1' -> '0')
                key_prev  <= key_clean;
                fall_edge := key_prev and (not key_clean);

                -- Left (KEY3) / Right (KEY2) movement
                if fall_edge(3) = '1' and fall_edge(2) = '0' then
                    if hole_idx = 0 then
                        hole_idx <= to_unsigned(MAX_HOLE, 3);
                    else
                        hole_idx <= hole_idx - 1;
                    end if;
                elsif fall_edge(2) = '1' and fall_edge(3) = '0' then
                    if hole_idx = MAX_HOLE then
                        hole_idx <= to_unsigned(0, 3);
                    else
                        hole_idx <= hole_idx + 1;
                    end if;
                end if;

                -- Strike (KEY0): fires only on the clean falling edge of KEY0
                hand.strike <= fall_edge(0);
            end if;
        end if;
    end process;

    hand.hole_idx <= hole_idx;

end architecture rtl;