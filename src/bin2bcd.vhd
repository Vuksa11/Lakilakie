-- bin2bcd.vhd
-- Kombinaciona konverzija binarnog broja u BCD (double dabble / shift-add-3)
-- Podrazumevano: 7-bitni ulaz (0..127), 3 BCD cifre (stotine, desetice, jedinice)
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity bin2bcd is
    generic (
        G_BIN_WIDTH : integer := 7;    -- sirina binarnog ulaza
        G_DIGITS    : integer := 3     -- broj BCD cifara na izlazu
    );
    port (
        bin : in  std_logic_vector(G_BIN_WIDTH - 1 downto 0);
        bcd : out std_logic_vector(4 * G_DIGITS - 1 downto 0)
        -- bcd(3 downto 0) = jedinice, bcd(7 downto 4) = desetice, ...
    );
end entity bin2bcd;

architecture behavioral of bin2bcd is
begin

    process (bin)
        variable v_bcd : unsigned(4 * G_DIGITS - 1 downto 0);
        variable v_bin : unsigned(G_BIN_WIDTH - 1 downto 0);
    begin
        v_bcd := (others => '0');
        v_bin := unsigned(bin);

        for i in 0 to G_BIN_WIDTH - 1 loop
            -- svaka BCD cifra >= 5 dobija +3 pre pomeranja
            for d in 0 to G_DIGITS - 1 loop
                if v_bcd(4 * d + 3 downto 4 * d) > 4 then
                    v_bcd(4 * d + 3 downto 4 * d) := v_bcd(4 * d + 3 downto 4 * d) + 3;
                end if;
            end loop;
            -- pomeri sve ulevo, MSB binarnog broja ulazi u BCD
            v_bcd := v_bcd(v_bcd'high - 1 downto 0) & v_bin(v_bin'high);
            v_bin := v_bin(v_bin'high - 1 downto 0) & '0';
        end loop;

        bcd <= std_logic_vector(v_bcd);
    end process;

end architecture behavioral;
