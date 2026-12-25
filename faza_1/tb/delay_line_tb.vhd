----------------------------------------------------------------------------------
-- delay_line_tb: kasnjenja 0, 1 i 5, sa resetom podataka i bez njega.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use work.tb_pkg.all;

entity delay_line_tb is
end delay_line_tb;

architecture Test of delay_line_tb is
    signal clk      : std_logic := '0';
    signal reset    : std_logic := '1';
    signal d        : std_logic_vector(7 downto 0) := (others => '0');
    signal q0, q1, q5, q5_nr : std_logic_vector(7 downto 0);
    signal sim_done : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut0 : entity work.delay_line generic map (G_WIDTH => 8, G_DELAY => 0)
        port map (clk => clk, reset => reset, d_in => d, d_out => q0);
    dut1 : entity work.delay_line generic map (G_WIDTH => 8, G_DELAY => 1)
        port map (clk => clk, reset => reset, d_in => d, d_out => q1);
    dut5 : entity work.delay_line generic map (G_WIDTH => 8, G_DELAY => 5)
        port map (clk => clk, reset => reset, d_in => d, d_out => q5);
    dut5_nr : entity work.delay_line generic map (G_WIDTH => 8, G_DELAY => 5, G_RESET => false)
        port map (clk => clk, reset => reset, d_in => d, d_out => q5_nr);

    process
        type t_hist is array (0 to 5) of std_logic_vector(7 downto 0);
        variable raw     : t_hist := (others => (others => '0'));     -- bez uticaja reseta
        variable cleared : t_hist := (others => (others => '0'));     -- reset brise
        variable seed    : t_seed := (5, 6);
        variable v       : std_logic_vector(7 downto 0);
        variable r       : std_logic;
        variable checks, errors : natural := 0;
    begin
        for i in 1 to 6 loop                    -- popuni i liniju bez reseta poznatim nulama
            wait until rising_edge(clk);
        end loop;
        for i in 1 to 2000 loop
            random_vector(seed, v);
            random_bit(seed, 5, r);
            d     <= v;
            reset <= r;
            wait for 1 ns;                      -- G_DELAY = 0 je obicna zica
            if q0 /= v then
                errors := errors + 1;
            end if;
            wait until rising_edge(clk);
            wait for 1 ns;
            raw := v & raw(0 to 4);
            if r = '1' then
                cleared := (others => (others => '0'));
            else
                cleared := v & cleared(0 to 4);
            end if;
            if q1 /= cleared(0) or q5 /= cleared(4) or q5_nr /= raw(4) then
                errors := errors + 1;
            end if;
            checks := checks + 1;
        end loop;
        finish("delay_line_tb", checks, errors);
        sim_done <= true;
        wait;
    end process;
end Test;
