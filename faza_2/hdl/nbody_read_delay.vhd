----------------------------------------------------------------------------------
-- nbody_read_delay: poravnava oznake zahteva sa podacima iz memorije.
--
-- Podatak stize G_MEM_LATENCY (2) taktova posle adrese, pa toliko kasne i oznake
-- zahteva. Adresa procitanog tela postaje body_index, a request_valid body_valid.
-- Sami podaci (x, y, m) ne prolaze kroz ovaj modul: njih vec kasni memorija.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity nbody_read_delay is
    generic (
        G_ADDR_BW     : natural  := 10;
        G_MEM_LATENCY : positive := 2
    );
    port (
        clk             : in  std_logic;
        reset           : in  std_logic;
        -- oznake uz adresu
        rd_addr         : in  std_logic_vector(G_ADDR_BW-1 downto 0);
        request_valid   : in  std_logic;
        load_target_in  : in  std_logic;
        round_base_in   : in  std_logic_vector(G_ADDR_BW-1 downto 0);
        round_first_in  : in  std_logic;
        round_last_in   : in  std_logic;
        -- iste oznake uz podatak
        body_index      : out std_logic_vector(G_ADDR_BW-1 downto 0);
        body_valid      : out std_logic;
        load_target_out : out std_logic;
        round_base_out  : out std_logic_vector(G_ADDR_BW-1 downto 0);
        round_first_out : out std_logic;
        round_last_out  : out std_logic
    );
end nbody_read_delay;

architecture Structural of nbody_read_delay is
begin

    index_delay : entity work.delay_line
        generic map (G_WIDTH => G_ADDR_BW, G_DELAY => G_MEM_LATENCY)
        port map (clk => clk, reset => reset, d_in => rd_addr, d_out => body_index);

    base_delay : entity work.delay_line
        generic map (G_WIDTH => G_ADDR_BW, G_DELAY => G_MEM_LATENCY)
        port map (clk => clk, reset => reset, d_in => round_base_in, d_out => round_base_out);

    flags_delay : entity work.delay_line
        generic map (G_WIDTH => 4, G_DELAY => G_MEM_LATENCY)
        port map (clk => clk, reset => reset,
                  d_in(0)  => request_valid,   d_in(1)  => load_target_in,
                  d_in(2)  => round_first_in,  d_in(3)  => round_last_in,
                  d_out(0) => body_valid,      d_out(1) => load_target_out,
                  d_out(2) => round_first_out, d_out(3) => round_last_out);

end Structural;
