library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity sprite_rom is
    generic (
        INIT_FILE : string := "../mem/sprites.mif"
    );
    port (
        clk  : in  std_logic;
        addr : in  std_logic_vector(12 downto 0); -- 8192 words (8 sprites x 32x32)
        data : out std_logic_vector(23 downto 0)  -- RGB888
    );
end entity sprite_rom;

architecture rtl of sprite_rom is

    type rom_t is array (0 to 8191) of std_logic_vector(23 downto 0);

    impure function load_mif(file_name : string) return rom_t is
        file f          : text;
        variable status : file_open_status;
        variable l      : line;
        variable ch     : character;
        variable ok     : boolean;
        variable mem    : rom_t := (others => (others => '0'));
        variable addr_v : natural := 0;
        variable data_v : std_logic_vector(23 downto 0) := (others => '0');
        variable in_content : boolean := false;
        variable reading_addr : boolean := true;

        function hex_val(c : character) return natural is
        begin
            case c is
                when '0' to '9' => return character'pos(c) - character'pos('0');
                when 'A' to 'F' => return character'pos(c) - character'pos('A') + 10;
                when 'a' to 'f' => return character'pos(c) - character'pos('a') + 10;
                when others     => return 0;
            end case;
        end function;

        function is_hex(c : character) return boolean is
        begin
            return (c >= '0' and c <= '9') or
                   (c >= 'A' and c <= 'F') or
                   (c >= 'a' and c <= 'f');
        end function;
    begin
        file_open(status, f, file_name, read_mode);
        if status /= open_ok then
            report "sprite_rom: Could not open MIF file: " & file_name severity warning;
            return mem;
        end if;

        while not endfile(f) loop
            readline(f, l);
            if not in_content then
                -- Wait for "CONTENT BEGIN"
                if l'length >= 13 and l.all(1 to 13) = "CONTENT BEGIN" then
                    in_content := true;
                end if;
            else
                exit when l'length >= 4 and l.all(1 to 4) = "END;";
                addr_v := 0;
                data_v := (others => '0');
                reading_addr := true;

                while l'length > 0 loop
                    read(l, ch, ok);
                    exit when not ok;
                    exit when ch = '-' or ch = '%'; -- skip comments
                    if ch = ':' then
                        reading_addr := false;
                    elsif ch = ';' then
                        if addr_v <= 8191 then
                            mem(addr_v) := data_v;
                        end if;
                        exit;
                    elsif is_hex(ch) then
                        if reading_addr then
                            addr_v := addr_v * 16 + hex_val(ch);
                        else
                            data_v := data_v(19 downto 0) & std_logic_vector(to_unsigned(hex_val(ch), 4));
                        end if;
                    end if;
                end loop;
            end if;
        end loop;

        file_close(f);
        return mem;
    end function load_mif;

    signal rom : rom_t := load_mif(INIT_FILE);
    signal q   : std_logic_vector(23 downto 0) := (others => '0');

begin

    -- Synchronous 1-cycle registered read for M20K BRAM inference
    process(clk)
    begin
        if rising_edge(clk) then
            q <= rom(to_integer(unsigned(addr)));
        end if;
    end process;

    data <= q;

end architecture rtl;