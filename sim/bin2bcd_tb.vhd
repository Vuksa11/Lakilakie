-- bin2bcd_tb.vhd
-- Iscrpni test: svi ulazi 0..127 se porede sa ocekivanim ciframa
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity bin2bcd_tb is
end entity bin2bcd_tb;

architecture sim of bin2bcd_tb is
    signal bin : std_logic_vector(6 downto 0) := (others => '0');
    signal bcd : std_logic_vector(11 downto 0);
    signal stotine, desetice, jedinice : integer;
begin

    dut : entity work.bin2bcd
        generic map (G_BIN_WIDTH => 7, G_DIGITS => 3)
        port map (bin => bin, bcd => bcd);

    stotine  <= to_integer(unsigned(bcd(11 downto 8)));
    desetice <= to_integer(unsigned(bcd(7 downto 4)));
    jedinice <= to_integer(unsigned(bcd(3 downto 0)));

    process
        variable errors : integer := 0;
    begin
        for n in 0 to 127 loop
            bin <= std_logic_vector(to_unsigned(n, 7));
            wait for 10 ns;
            if stotine /= n / 100 or desetice /= (n / 10) mod 10 or jedinice /= n mod 10 then
                report "Greska za " & integer'image(n) severity error;
                errors := errors + 1;
            end if;
        end loop;
        report "Test zavrsen, broj gresaka: " & integer'image(errors);
        wait;
    end process;

end architecture sim;
