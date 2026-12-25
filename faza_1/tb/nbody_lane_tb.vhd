----------------------------------------------------------------------------------
-- nbody_lane_tb: ceo procesni lanac, prema Pajton modelu (lane_vectors.txt).
--
-- Runde razlicitih duzina (i od jednog para) idu jedna za drugom. Prvi prolaz je bez pauza,
-- a drugi sa slucajnim pauzama. Rezultat mora da izadje tacno C_LAT_LANE taktova posle
-- poslednjeg para runde, sa ispravnim indeksom tela, i ni u jednom drugom taktu.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use STD.TEXTIO.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;
use work.tb_pkg.all;

entity nbody_lane_tb is
end nbody_lane_tb;

architecture Test of nbody_lane_tb is
    constant C_EXP_BW : natural := 1 + 10 + 2*C_A_BW;
    signal clk            : std_logic := '0';
    signal reset          : std_logic := '1';
    signal xi, yi, xj, yj : std_logic_vector(C_POS_BW-1 downto 0) := (others => '0');
    signal mj             : std_logic_vector(C_M_BW-1 downto 0) := (others => '0');
    signal eps2           : std_logic_vector(C_R2_BW-1 downto 0) := (others => '0');
    signal valid, first, last : std_logic := '0';
    signal index          : std_logic_vector(9 downto 0) := (others => '0');
    signal ax, ay         : signed(C_A_BW-1 downto 0);
    signal result_index   : std_logic_vector(9 downto 0);
    signal result_valid   : std_logic;
    signal exp_in, exp_out : std_logic_vector(C_EXP_BW-1 downto 0) := (others => '0');
    signal sim_done       : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.nbody_lane
        generic map (G_ADDR_BW => 10)
        port map (clk => clk, reset => reset, xi => signed(xi), yi => signed(yi), xj => signed(xj),
                  yj => signed(yj), mj => unsigned(mj), eps2 => unsigned(eps2),
                  pair_valid => valid, pair_first => first, pair_last => last,
                  target_index => index, ax => ax, ay => ay, result_index => result_index,
                  result_valid => result_valid);

    expected : entity work.tb_delay
        generic map (G_WIDTH => C_EXP_BW, G_DELAY => C_LAT_LANE)
        port map (clk => clk, reset => reset, d_in => exp_in, d_out => exp_out);

    stimulus : process
        file f        : text;
        variable l    : line;
        variable seed : t_seed := (19, 20);
        variable pos  : std_logic_vector(C_POS_BW-1 downto 0);
        variable m    : std_logic_vector(C_M_BW-1 downto 0);
        variable e    : std_logic_vector(C_R2_BW-1 downto 0);
        variable idx  : std_logic_vector(9 downto 0);
        variable a, b : std_logic_vector(C_A_BW-1 downto 0);
        variable vf, vl, idle : std_logic;
    begin
        for pass in 0 to 1 loop
            reset <= '1';
            file_open(f, "lane_vectors.txt", read_mode);
            readline(f, l);
            read_vector(l, e);
            eps2 <= e;
            wait until rising_edge(clk);
            wait until rising_edge(clk);
            reset <= '0';
            while not endfile(f) loop
                readline(f, l);
                read_vector(l, pos);  xi <= pos;
                read_vector(l, pos);  yi <= pos;
                read_vector(l, pos);  xj <= pos;
                read_vector(l, pos);  yj <= pos;
                read_vector(l, m);    mj <= m;
                read_bit(l, vf);      first <= vf;
                read_bit(l, vl);      last <= vl;
                read_vector(l, idx);  index <= idx;
                read_vector(l, a);    read_vector(l, b);
                exp_in <= vl & idx & a & b;
                valid  <= '1';
                wait until rising_edge(clk);
                valid  <= '0';
                exp_in(exp_in'high) <= '0';
                if pass = 1 then
                    loop
                        random_bit(seed, 40, idle);
                        exit when idle = '0';
                        random_vector(seed, pos);  xj <= pos;
                        random_bit(seed, 50, vf);  first <= vf;
                        random_bit(seed, 50, vl);  last <= vl;
                        wait until rising_edge(clk);
                    end loop;
                end if;
            end loop;
            file_close(f);
            for i in 1 to C_LAT_LANE+3 loop
                wait until rising_edge(clk);
            end loop;
        end loop;
        sim_done <= true;
        wait;
    end process;

    checker : process
        variable checks, errors : natural := 0;
    begin
        wait until rising_edge(clk) or sim_done;
        if sim_done then
            finish("nbody_lane_tb", checks, errors);
            wait;
        end if;
        if reset = '0' then
            if result_valid /= exp_out(exp_out'high) then
                errors := errors + 1;
                report "GRESKA: result_valid u pogresnom taktu" severity error;
            elsif result_valid = '1' then
                checks := checks + 1;
                if result_index & std_logic_vector(ax) & std_logic_vector(ay)
                   /= exp_out(exp_out'high-1 downto 0) then
                    errors := errors + 1;
                    report "GRESKA: pogresno ubrzanje ili indeks" severity error;
                end if;
            end if;
        end if;
    end process;
end Test;
