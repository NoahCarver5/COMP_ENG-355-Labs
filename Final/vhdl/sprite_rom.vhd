library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity sprite_rom is
    generic (
        INIT_FILE : string := "sprites.mif"
    );
    port (
        clk  : in  std_logic;
        addr : in  std_logic_vector(12 downto 0);
        data : out std_logic_vector(23 downto 0)
    );
end entity sprite_rom;

architecture rtl of sprite_rom is

    -- 8 sprites x 32x32 pixels = 8192 words x 24-bit RGB888
    type rom_t is array (0 to 8191) of std_logic_vector(23 downto 0);

    signal rom : rom_t := (others => x"FF00FF");

    -- Quartus Prime M20K BRAM initialization from .mif
    attribute ram_init_file : string;
    attribute ram_init_file of rom : signal is INIT_FILE;

    attribute ramstyle : string;
    attribute ramstyle of rom : signal is "M20K";

begin

    -- Synchronous 1-cycle read
    process(clk)
    begin
        if rising_edge(clk) then
            data <= rom(to_integer(unsigned(addr)));
        end if;
    end process;

end architecture rtl;