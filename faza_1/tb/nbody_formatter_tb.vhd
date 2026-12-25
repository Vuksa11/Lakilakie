----------------------------------------------------------------------------------
-- nbody_formatter_tb: zaokruzivanje i zasicenje izlaza prema Pajton modelu
-- (format_vectors.txt). Osa y dobija vrednosti sa jednim redom zakasnjenja.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use STD.TEXTIO.ALL;
use work.nbody_pkg.all;
use work.tb_pkg.all;

entity nbody_formatter_tb is
end nbody_formatter_tb;

architecture Test of nbody_formatter_tb is
    signal clk          : std_logic := '0';
    signal reset        : std_logic := '1';
    signal sum_x, sum_y : signed(C_C_BW-1 downto 0) := (others => '0');
    signal index        : std_logic_vector(9 downto 0) := (others => '0');
    signal sum_valid    : std_logic := '0';
    signal ax, ay       : signed(C_A_BW-1 downto 0);
    signal result_index : std_logic_vector(9 downto 0);
    signal result_valid : std_logic;
    signal sim_done     : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.nbody_formatter
        generic map (G_ADDR_BW => 10)
        port map (clk => clk, reset => reset, sum_x => sum_x, sum_y => sum_y, sum_index => index,
                  sum_valid => sum_valid, ax => ax, ay => ay, result_index => result_index,
                  result_valid => result_valid);

    process
        file f        : text open read_mode is "format_vectors.txt";
        variable l    : line;
        variable seed : t_seed := (17, 18);
        variable s, s_prev : std_logic_vector(C_C_BW-1 downto 0) := (others => '0');
        variable a, a_prev : std_logic_vector(C_A_BW-1 downto 0) := (others => '0');
        variable idx  : std_logic_vector(9 downto 0);
        variable checks, errors : natural := 0;
    begin
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        wait for 1 ns;
        reset <= '0';
        while not endfile(f) loop
            s_prev := s;
            a_prev := a;
            readline(f, l);
            read_vector(l, s);
            read_vector(l, a);
            random_vector(seed, idx);
            sum_x     <= signed(s);
            sum_y     <= signed(s_prev);
            index     <= idx;
            sum_valid <= '1';
            wait until rising_edge(clk);
            wait for 1 ns;
            checks := checks + 1;
            if result_valid /= '1' or ax /= signed(a) or ay /= signed(a_prev)
               or result_index /= idx then
                errors := errors + 1;
                report "GRESKA: zbir " & image(s) & " -> " & image(std_logic_vector(ax))
                    & ", ocekivano " & image(a) severity error;
            end if;
            -- bez sum_valid izlaz cuva vrednost
            sum_valid <= '0';
            sum_x     <= not signed(s);
            wait until rising_edge(clk);
            wait for 1 ns;
            if result_valid /= '0' or ax /= signed(a) then
                errors := errors + 1;
                report "GRESKA: izlaz se promenio bez sum_valid" severity error;
            end if;
        end loop;
        finish("nbody_formatter_tb", checks, errors);
        sim_done <= true;
        wait;
    end process;
end Test;
