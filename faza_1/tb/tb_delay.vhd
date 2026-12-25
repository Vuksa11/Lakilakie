----------------------------------------------------------------------------------
-- tb_delay: kasni ocekivane vrednosti u testbencevima (samo simulacija).
--
-- Namerno nije iskoriscen modul delay_line, da greska u njemu ne bi ostala nevidljiva.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity tb_delay is
    generic (
        G_WIDTH : positive;
        G_DELAY : positive
    );
    port (
        clk   : in  std_logic;
        reset : in  std_logic;
        d_in  : in  std_logic_vector(G_WIDTH-1 downto 0);
        d_out : out std_logic_vector(G_WIDTH-1 downto 0)
    );
end tb_delay;

architecture Test of tb_delay is
begin
    process(clk)
        type t_hist is array (0 to G_DELAY-1) of std_logic_vector(G_WIDTH-1 downto 0);
        variable hist : t_hist := (others => (others => '0'));
        variable pos  : natural range 0 to G_DELAY-1 := 0;
    begin
        if rising_edge(clk) then
            if reset = '1' then
                hist := (others => (others => '0'));
            else
                hist(pos) := d_in;
            end if;
            pos   := (pos + 1) mod G_DELAY;
            d_out <= hist(pos);
        end if;
    end process;
end Test;
