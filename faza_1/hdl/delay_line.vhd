----------------------------------------------------------------------------------
-- delay_line: linija za kasnjenje, d_out je d_in zakasnjen za G_DELAY taktova.
--
-- To je niz registara za podatke, a ne kasnjenje signala takta. Koristi se svuda
-- gde podatak mora da saceka rezultat iz duzeg dela pajplajna.
--   G_DELAY = 0     : obicna zica
--   G_RESET = true  : reset brise sve registre (usvojeno resenje)
--   G_RESET = false : bez reseta, za podatke ciju ispravnost prati signal valid
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity delay_line is
    generic (
        G_WIDTH : positive := 1;
        G_DELAY : natural  := 1;
        G_RESET : boolean  := true
    );
    port (
        clk   : in  std_logic;
        reset : in  std_logic;          -- sinhroni reset, aktivan na '1'
        d_in  : in  std_logic_vector(G_WIDTH-1 downto 0);
        d_out : out std_logic_vector(G_WIDTH-1 downto 0)
    );
end delay_line;

architecture Behavioral of delay_line is
    type t_regs is array (1 to G_DELAY) of std_logic_vector(G_WIDTH-1 downto 0);
begin

    no_delay : if G_DELAY = 0 generate
        d_out <= d_in;
    end generate;

    with_delay : if G_DELAY > 0 generate
        signal regs : t_regs;
    begin
        process(clk)
        begin
            if rising_edge(clk) then
                if G_RESET and reset = '1' then
                    regs <= (others => (others => '0'));
                else
                    regs(1) <= d_in;
                    for i in 2 to G_DELAY loop
                        regs(i) <= regs(i-1);
                    end loop;
                end if;
            end if;
        end process;

        d_out <= regs(G_DELAY);
    end generate;

end Behavioral;
