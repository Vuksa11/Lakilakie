----------------------------------------------------------------------------------
-- kick_drift_pipeline_tb: kick, drift i spojeni prolaz prema Pajton modelu
-- (kick_drift_vectors.txt): zaokruzivanje na polovini, zasicenje brzine i polozaja u oba
-- smera i granica opsega. Proverava se i tacan takt izlaza.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use STD.TEXTIO.ALL;
use work.nbody_pkg.all;
use work.nbody_integ_pkg.all;
use work.tb_pkg.all;

entity kick_drift_pipeline_tb is
end kick_drift_pipeline_tb;

architecture Test of kick_drift_pipeline_tb is
    constant C_EXP_BW : natural := 1 + C_POS_BW + C_V_BW + 1;
    signal clk       : std_logic := '0';
    signal reset     : std_logic := '1';
    signal mode      : std_logic_vector(1 downto 0) := "01";
    signal pos       : std_logic_vector(C_POS_BW-1 downto 0) := (others => '0');
    signal vel       : std_logic_vector(C_V_BW-1 downto 0) := (others => '0');
    signal acc       : std_logic_vector(C_A_BW-1 downto 0) := (others => '0');
    signal valid_in  : std_logic := '0';
    signal pos_out   : signed(C_POS_BW-1 downto 0);
    signal vel_out   : signed(C_V_BW-1 downto 0);
    signal at_limit, valid_out : std_logic;
    signal exp_in, exp_out : std_logic_vector(C_EXP_BW-1 downto 0) := (others => '0');
    signal sim_done  : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.kick_drift_pipeline
        port map (clk => clk, reset => reset, do_kick => mode(0), do_drift => mode(1),
                  pos_in => signed(pos), vel_in => signed(vel), acc_in => signed(acc),
                  valid_in => valid_in, pos_out => pos_out, vel_out => vel_out,
                  at_limit => at_limit, valid_out => valid_out);

    expected : entity work.tb_delay
        generic map (G_WIDTH => C_EXP_BW, G_DELAY => C_LAT_KICK_DRIFT)
        port map (clk => clk, reset => reset, d_in => exp_in, d_out => exp_out);

    stimulus : process
        file f        : text open read_mode is "kick_drift_vectors.txt";
        variable l    : line;
        variable seed : t_seed := (31, 32);
        variable vm   : std_logic_vector(1 downto 0);
        variable p, p2 : std_logic_vector(C_POS_BW-1 downto 0);
        variable v, v2 : std_logic_vector(C_V_BW-1 downto 0);
        variable a    : std_logic_vector(C_A_BW-1 downto 0);
        variable lim, idle : std_logic;
    begin
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        reset <= '0';
        while not endfile(f) loop
            readline(f, l);
            read_vector(l, vm);  read_vector(l, p);   read_vector(l, v);  read_vector(l, a);
            read_vector(l, p2);  read_vector(l, v2);  read_bit(l, lim);
            if vm /= mode then                      -- vrsta prolaza se menja samo kad je prazno
                for i in 1 to C_LAT_KICK_DRIFT+1 loop
                    wait until rising_edge(clk);
                end loop;
                mode <= vm;
            end if;
            pos      <= p;
            vel      <= v;
            acc      <= a;
            exp_in   <= '1' & p2 & v2 & lim;
            valid_in <= '1';
            wait until rising_edge(clk);
            valid_in <= '0';
            exp_in(exp_in'high) <= '0';
            loop
                random_bit(seed, 25, idle);
                exit when idle = '0';
                random_vector(seed, v);  vel <= v;
                wait until rising_edge(clk);
            end loop;
        end loop;
        for i in 1 to C_LAT_KICK_DRIFT+3 loop
            wait until rising_edge(clk);
        end loop;
        sim_done <= true;
        wait;
    end process;

    checker : process
        variable checks, errors : natural := 0;
    begin
        wait until rising_edge(clk) or sim_done;
        if sim_done then
            finish("kick_drift_pipeline_tb", checks, errors);
            wait;
        end if;
        if reset = '0' then
            if valid_out /= exp_out(exp_out'high) then
                errors := errors + 1;
                report "GRESKA: valid_out u pogresnom taktu" severity error;
            elsif valid_out = '1' then
                checks := checks + 1;
                if std_logic_vector(pos_out) & std_logic_vector(vel_out) & at_limit
                   /= exp_out(exp_out'high-1 downto 0) then
                    errors := errors + 1;
                    report "GRESKA: pogresan polozaj, brzina ili oznaka granice" severity error;
                end if;
            end if;
        end if;
    end process;
end Test;
