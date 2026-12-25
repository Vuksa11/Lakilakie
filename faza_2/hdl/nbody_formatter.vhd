----------------------------------------------------------------------------------
-- nbody_formatter: stepen S10 procesnog lanca, zbir -> ubrzanje.
--
--   A = sat( (ACC + 2^(C_S_A-1)) >> C_S_A )
--
-- Zbir (Q24.24) se zaokruzuje na najblizi i zasicuje na izlazni format (Q12.20).
-- Izlazi se menjaju samo kada stigne nov zbir. Kasnjenje je jedan takt.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;

entity nbody_formatter is
    generic (
        G_ADDR_BW : natural := 10
    );
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        sum_x        : in  signed(C_C_BW-1 downto 0);
        sum_y        : in  signed(C_C_BW-1 downto 0);
        sum_index    : in  std_logic_vector(G_ADDR_BW-1 downto 0);
        sum_valid    : in  std_logic;
        ax           : out signed(C_A_BW-1 downto 0);
        ay           : out signed(C_A_BW-1 downto 0);
        result_index : out std_logic_vector(G_ADDR_BW-1 downto 0);
        result_valid : out std_logic
    );
end nbody_formatter;

architecture Behavioral of nbody_formatter is
begin

    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                ax           <= (others => '0');
                ay           <= (others => '0');
                result_index <= (others => '0');
                result_valid <= '0';
            else
                result_valid <= sum_valid;
                if sum_valid = '1' then
                    ax           <= saturate(round_shift(sum_x, C_S_A), C_A_BW);
                    ay           <= saturate(round_shift(sum_y, C_S_A), C_A_BW);
                    result_index <= sum_index;
                end if;
            end if;
        end if;
    end process;

end Behavioral;
