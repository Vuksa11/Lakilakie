----------------------------------------------------------------------------------
-- nbody_accumulator: stepen S9 procesnog lanca, sabiranje doprinosa jedne runde.
--
-- Prvi doprinos runde (first_in) zamenjuje staru vrednost akumulatora, a ostali se
-- dodaju. Uz poslednji doprinos (last_in) u registar ulazi konacan zbir, pa takt
-- kasnije sum_valid = '1' oznacava da su sum_x i sum_y gotovi za telo sum_index.
-- Sledeca runda moze da pocne vec u narednom taktu: tada formatter preuzima stari
-- zbir na istoj ivici na kojoj ga prvi doprinos nove runde zamenjuje.
--
-- Takt bez podatka (valid_in = '0') ne menja zbir. Zbirovi se ne zasicuju: 48 bita
-- je dovoljno za 1024 tela uz eps = 0,03 (tekst zadatka, tabela 11).
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;

entity nbody_accumulator is
    generic (
        G_ADDR_BW : natural := 10
    );
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        cx_in        : in  signed(C_C_BW-1 downto 0);
        cy_in        : in  signed(C_C_BW-1 downto 0);
        valid_in     : in  std_logic;
        first_in     : in  std_logic;       -- prvi par runde
        last_in      : in  std_logic;       -- poslednji par runde
        target_index : in  std_logic_vector(G_ADDR_BW-1 downto 0);  -- telo i
        sum_x        : out signed(C_C_BW-1 downto 0);
        sum_y        : out signed(C_C_BW-1 downto 0);
        sum_index    : out std_logic_vector(G_ADDR_BW-1 downto 0);
        sum_valid    : out std_logic
    );
end nbody_accumulator;

architecture Behavioral of nbody_accumulator is
    signal acc_x_r, acc_y_r : signed(C_C_BW-1 downto 0);
    signal index_r : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal valid_r : std_logic;
begin

    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                acc_x_r <= (others => '0');
                acc_y_r <= (others => '0');
                index_r <= (others => '0');
                valid_r <= '0';
            else
                valid_r <= valid_in and last_in;

                if valid_in = '1' then
                    if first_in = '1' then
                        acc_x_r <= cx_in;
                        acc_y_r <= cy_in;
                    else
                        acc_x_r <= acc_x_r + cx_in;
                        acc_y_r <= acc_y_r + cy_in;
                    end if;

                    if last_in = '1' then
                        index_r <= target_index;
                    end if;
                end if;
            end if;
        end if;
    end process;

    sum_x     <= acc_x_r;
    sum_y     <= acc_y_r;
    sum_index <= index_r;
    sum_valid <= valid_r;

end Behavioral;
