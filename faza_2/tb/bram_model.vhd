----------------------------------------------------------------------------------
-- bram_model: model blok memorije iz Block Design-a, samo za simulaciju.
--
-- 1024 reci od 32 bita i dva porta, sa kasnjenjem citanja od jednog takta:
--   port A : strana procesora, adresa reci (u testu zamenjuje AXI BRAM Controller)
--   port B : strana omotaca, bajtovska adresa i cetiri dozvole upisa, kao u modu
--            "BRAM Controller"
-- Izlaz memorije je na pocetku nula, kao posle konfigurisanja FPGA cipa.
-- Posle upisa izlaz istog porta je namerno pogresan (komplement upisanog podatka): tako bi
-- se videlo ako bi dizajn zavisio od podesavanja memorije (Write First, Read First ili No
-- Change).
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity bram_model is
    port (
        clk    : in  std_logic;
        a_we   : in  std_logic;
        a_addr : in  std_logic_vector(9 downto 0);
        a_din  : in  std_logic_vector(31 downto 0);
        a_dout : out std_logic_vector(31 downto 0) := (others => '0');
        b_en   : in  std_logic;
        b_we   : in  std_logic_vector(3 downto 0);
        b_addr : in  std_logic_vector(31 downto 0);
        b_din  : in  std_logic_vector(31 downto 0);
        b_dout : out std_logic_vector(31 downto 0) := (others => '0')
    );
end bram_model;

architecture Test of bram_model is
begin
    process(clk)
        type t_mem is array (0 to 1023) of std_logic_vector(31 downto 0);
        variable mem  : t_mem := (others => (others => '0'));
        variable word : natural range 0 to 1023;
    begin
        if rising_edge(clk) then
            a_dout <= mem(to_integer(unsigned(a_addr)));
            if b_en = '1' then
                assert unsigned(b_addr(31 downto 12)) = 0 and b_addr(1 downto 0) = "00"
                    report "GRESKA: adresa bloka memorije van opsega ili nije poravnata" severity error;
                word := to_integer(unsigned(b_addr(11 downto 2)));
                if b_we = "0000" then
                    b_dout <= mem(word);
                else
                    b_dout <= not b_din;
                    for i in 0 to 3 loop
                        if b_we(i) = '1' then
                            mem(word)(8*i+7 downto 8*i) := b_din(8*i+7 downto 8*i);
                        end if;
                    end loop;
                end if;
            end if;
            if a_we = '1' then
                mem(to_integer(unsigned(a_addr))) := a_din;
            end if;
        end if;
    end process;
end Test;
