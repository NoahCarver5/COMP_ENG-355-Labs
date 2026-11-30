library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.whac_pkg.all;

entity renderer is
    port (
        clk         : in  std_logic;
        pixel_req   : in  std_logic;
        pixel_x     : in  unsigned(9 downto 0); -- 0..639
        pixel_y     : in  unsigned(8 downto 0); -- 0..479
        game_state  : in  game_state_t;
        mole_state  : in  mole_state_array_t;   -- array(0 to 5)
        hand        : in  hand_t;

        -- Single-port interface to sprite_rom (13-bit addr for 8 x 32x32 sprites)
        sprite_addr : out std_logic_vector(12 downto 0);
        sprite_data : in  std_logic_vector(23 downto 0);

        pixel_rgb   : out std_logic_vector(23 downto 0);
        pixel_valid : out std_logic
    );
end entity renderer;

architecture rtl of renderer is

    constant SPRITE_W    : integer  := 32;
    constant SPRITE_H    : integer  := 32;
    constant SPRITE_HALF : integer  := 16;
    constant TRANS_COLOR : std_logic_vector(23 downto 0) := x"FF00FF";

    -- Uses HOLE_CX, HOLE_CY, HOLE_R, and NUM_HOLES directly from whac_pkg
    constant HOLE_R2     : integer := HOLE_R * HOLE_R;

    -- Palette (RGB888)
    constant COL_BG        : std_logic_vector(23 downto 0) := x"2E8B57";
    constant COL_HOLE      : std_logic_vector(23 downto 0) := x"1E120D";
    constant COL_BANNER_BG : std_logic_vector(23 downto 0) := x"141414";
    constant COL_IDLE_BDR  : std_logic_vector(23 downto 0) := x"FFD700";
    constant COL_OVER_TXT  : std_logic_vector(23 downto 0) := x"FF4444";
    constant COL_TEXT      : std_logic_vector(23 downto 0) := x"FFFFFF";

    -- 8x8 Letter Font ROM for "PRESS START" & "GAME OVER"
    -- 0=G, 1=A, 2=M, 3=E, 4=O, 5=V, 6=R, 7=P, 8=S, 9=T
    type char_rom_t is array (0 to 79) of std_logic_vector(7 downto 0);
    constant CHAR_ROM : char_rom_t := (
        -- 0: 'G'
        "00111100","01100110","01100000","01101110","01100110","01100110","00111100","00000000",
        -- 1: 'A'
        "00011000","00111100","01100110","01100110","01111110","01100110","01100110","00000000",
        -- 2: 'M'
        "01100011","01110111","01111111","01101011","01100011","01100011","01100011","00000000",
        -- 3: 'E'
        "01111110","01100000","01100000","01111100","01100000","01100000","01111110","00000000",
        -- 4: 'O'
        "00111100","01100110","01100110","01100110","01100110","01100110","00111100","00000000",
        -- 5: 'V'
        "01100110","01100110","01100110","01100110","01100110","00111100","00011000","00000000",
        -- 6: 'R'
        "01111100","01100110","01100110","01111100","01111000","01101100","01100110","00000000",
        -- 7: 'P'
        "01111100","01100110","01100110","01111100","01100000","01100000","01100000","00000000",
        -- 8: 'S'
        "00111100","01100110","01100000","00111100","00000110","01100110","00111100","00000000",
        -- 9: 'T'
        "01111110","00011000","00011000","00011000","00011000","00011000","00011000","00000000"
    );

    -- Draws an 8x8 glyph scaled 3x (24x24 px) at top-left (ox, oy)
    function hit_char(c_idx : integer; px, py, ox, oy : integer) return boolean is
        variable dx, dy : integer;
        variable row    : std_logic_vector(7 downto 0);
    begin
        if (px >= ox) and (px < ox + 24) and (py >= oy) and (py < oy + 24) then
            dx  := (px - ox) / 3;
            dy  := (py - oy) / 3;
            row := CHAR_ROM(c_idx * 8 + dy);
            return row(7 - dx) = '1';
        end if;
        return false;
    end function;

    -- Pipeline registers to match sprite_rom's 1-cycle read latency
    signal base_color_d1  : std_logic_vector(23 downto 0) := COL_BG;
    signal overlay_on_d1  : std_logic := '0';
    signal overlay_col_d1 : std_logic_vector(23 downto 0) := COL_BG;
    signal sprite_hit_d1  : std_logic := '0';
    signal req_d1         : std_logic := '0';
    signal strike_flash   : std_logic := '0';

    -- Combinational outputs feeding sprite_rom address and Stage 1 registers
    signal comb_sprite_hit : std_logic;
    signal comb_sprite_id  : unsigned(2 downto 0);
    signal comb_sx         : unsigned(4 downto 0);
    signal comb_sy         : unsigned(4 downto 0);

begin

    ----------------------------------------------------------------------
    -- 1. 1-Frame Strike Flash Stretcher
    ----------------------------------------------------------------------
    flash_ctrl : process(clk)
    begin
        if rising_edge(clk) then
            if hand.strike = '1' then
                strike_flash <= '1';
            elsif (pixel_req = '1') and (pixel_x = 0) and (pixel_y = 0) then
                strike_flash <= '0';
            end if;
        end if;
    end process flash_ctrl;

    ----------------------------------------------------------------------
    -- 2. Combinational Sprite Address Resolver (feeds sprite_rom immediately)
    ----------------------------------------------------------------------
    sprite_addr_gen : process(all)
        variable px, py      : integer;
        variable sx, sy      : integer;
        variable sel         : integer range 0 to 7;
        variable has_mole    : boolean;
        variable has_hammer  : boolean;
    begin
        px  := to_integer(pixel_x);
        py  := to_integer(pixel_y);
        sel := to_integer(hand.hole_idx);

        comb_sprite_hit <= '0';
        comb_sprite_id  <= (others => '0');
        comb_sx         <= (others => '0');
        comb_sy         <= (others => '0');

        for i in 0 to NUM_HOLES - 1 loop
            sx := px - (HOLE_CX(i) - SPRITE_HALF);
            sy := py - (HOLE_CY(i) - SPRITE_HALF);

            if (sx >= 0) and (sx < SPRITE_W) and (sy >= 0) and (sy < SPRITE_H) then
                has_mole   := (mole_state(i) = VISIBLE);
                has_hammer := (sel = i);

                if has_mole and has_hammer then
                    comb_sprite_hit <= '1';
                    comb_sx         <= to_unsigned(sx, 5);
                    comb_sy         <= to_unsigned(sy, 5);
                    if strike_flash = '1' then
                        comb_sprite_id <= to_unsigned(4, 3); -- Mole + Hammer (flash)
                    else
                        comb_sprite_id <= to_unsigned(3, 3); -- Mole + Hammer (neutral)
                    end if;
                elsif has_mole then
                    comb_sprite_hit <= '1';
                    comb_sx         <= to_unsigned(sx, 5);
                    comb_sy         <= to_unsigned(sy, 5);
                    comb_sprite_id  <= to_unsigned(0, 3);     -- Mole only
                elsif has_hammer then
                    comb_sprite_hit <= '1';
                    comb_sx         <= to_unsigned(sx, 5);
                    comb_sy         <= to_unsigned(sy, 5);
                    if strike_flash = '1' then
                        comb_sprite_id <= to_unsigned(2, 3); -- Hammer only (flash)
                    else
                        comb_sprite_id <= to_unsigned(1, 3); -- Hammer only (neutral)
                    end if;
                end if;
            end if;
        end loop;
    end process sprite_addr_gen;

    sprite_addr <= std_logic_vector(comb_sprite_id) &
                   std_logic_vector(comb_sy) &
                   std_logic_vector(comb_sx);

    ----------------------------------------------------------------------
    -- 3. Stage 1: Compute Background, Holes & State Banners
    ----------------------------------------------------------------------
    stage1_layers : process(clk)
        variable px, py : integer;
        variable dx, dy : integer;
        variable bg_col : std_logic_vector(23 downto 0);
        variable ov_on  : std_logic;
        variable ov_col : std_logic_vector(23 downto 0);
    begin
        if rising_edge(clk) then
            px := to_integer(pixel_x);
            py := to_integer(pixel_y);

            -- Layer 1 & 2: Green Field + Dark Circle Holes
            bg_col := COL_BG;
            for i in 0 to NUM_HOLES - 1 loop
                dx := px - HOLE_CX(i);
                dy := py - HOLE_CY(i);
                if (dx * dx + dy * dy) <= HOLE_R2 then
                    bg_col := COL_HOLE;
                end if;
            end loop;

            -- Layer 3: Centered Start & Game Over Banners
            ov_on  := '0';
            ov_col := COL_BANNER_BG;

            case game_state is
                when IDLE =>
                    -- Banner box: x = 132..508 (376 px wide), y = 196..284 (88 px tall)
                    if (px >= 132) and (px < 508) and (py >= 196) and (py < 284) then
                        ov_on := '1';
                        -- 4 px gold border
                        if (px < 136) or (px >= 504) or (py < 200) or (py >= 280) then
                            ov_col := COL_IDLE_BDR;
                        -- "PRESS" (x = 158..294) + space + "START" (x = 342..478)
                        elsif hit_char(7, px, py, 158, 228) or -- P
                              hit_char(6, px, py, 186, 228) or -- R
                              hit_char(3, px, py, 214, 228) or -- E
                              hit_char(8, px, py, 242, 228) or -- S
                              hit_char(8, px, py, 270, 228) or -- S
                              hit_char(8, px, py, 342, 228) or -- S
                              hit_char(9, px, py, 370, 228) or -- T
                              hit_char(1, px, py, 398, 228) or -- A
                              hit_char(6, px, py, 426, 228) or -- R
                              hit_char(9, px, py, 454, 228) then -- T
                            ov_col := COL_TEXT;
                        end if;
                    end if;

                when GAME_OVER =>
                    -- Banner box: x = 160..480 (320 px wide), y = 196..284 (88 px tall)
                    if (px >= 160) and (px < 480) and (py >= 196) and (py < 284) then
                        ov_on := '1';
                        -- 4 px red border
                        if (px < 164) or (px >= 476) or (py < 200) or (py >= 280) then
                            ov_col := COL_OVER_TXT;
                        -- "GAME" (x = 186..298) + space + "OVER" (x = 342..454)
                        elsif hit_char(0, px, py, 186, 228) or -- G
                              hit_char(1, px, py, 214, 228) or -- A
                              hit_char(2, px, py, 242, 228) or -- M
                              hit_char(3, px, py, 270, 228) or -- E
                              hit_char(4, px, py, 342, 228) or -- O
                              hit_char(5, px, py, 370, 228) or -- V
                              hit_char(3, px, py, 398, 228) or -- E
                              hit_char(6, px, py, 426, 228) then -- R
                            ov_col := COL_TEXT;
                        end if;
                    end if;

                when PLAY =>
                    null;
            end case;

            base_color_d1  <= bg_col;
            overlay_on_d1  <= ov_on;
            overlay_col_d1 <= ov_col;
            sprite_hit_d1  <= comb_sprite_hit;
            req_d1         <= pixel_req;
        end if;
    end process stage1_layers;

    ----------------------------------------------------------------------
    -- 4. Stage 2: Final Priority Mux (1 cycle after pixel_req)
    ----------------------------------------------------------------------
    stage2_mux : process(all)
    begin
        pixel_valid <= req_d1;

        if overlay_on_d1 = '1' then
            pixel_rgb <= overlay_col_d1;
        elsif (sprite_hit_d1 = '1') and (sprite_data /= TRANS_COLOR) then
            pixel_rgb <= sprite_data;
        else
            pixel_rgb <= base_color_d1;
        end if;
    end process stage2_mux;

end architecture rtl;