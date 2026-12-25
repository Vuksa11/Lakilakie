----------------------------------------------------------------------------------
-- distance_pipeline_tb: DX, DY i R2 prema Pajton modelu (pair_vectors.txt), uz slucajne
-- pauze izmedju parova. Proverava se i tacan takt izlaza.
--
-- EPS2 je u akceleratoru isti tokom cele obrade. Ovde se menja od para do para, pa se
-- dovodi zakasnjen do stepena S3 u kome se koristi.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use STD.TEXTIO.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;
use work.tb_pkg.all;

entity distance_pipeline_tb is
end distance_pipeline_tb;

architecture Test of distance_pipeline_tb is
    constant C_EXP_BW : natural := 2*C_DX_BW + C_R2_BW + 1;
    signal clk            : std_logic := '0';
    signal reset          : std_logic := '1';
    signal xi, yi, xj, yj : std_logic_vector(C_POS_BW-1 downto 0) := (others => '0');
    signal eps2, eps2_d   : std_logic_vector(C_R2_BW-1 downto 0) := (others => '0');
    signal valid_in       : std_logic := '0';
    signal dx, dy         : signed(C_DX_BW-1 downto 0);
    signal r2             : unsigned(C_R2_BW-1 downto 0);
    signal valid_out      : std_logic;
    signal exp_in, exp_out : std_logic_vector(C_EXP_BW-1 downto 0) := (others => '0');
    signal sim_done       : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.distance_pipeline
        port map (clk => clk, reset => reset, xi => signed(xi), yi => signed(yi), xj => signed(xj),
                  yj => signed(yj), eps2 => unsigned(eps2_d), valid_in => valid_in,
                  dx_out => dx, dy_out => dy, r2_out => r2, valid_out => valid_out);

    eps2_delay : entity work.tb_delay
        generic map (G_WIDTH => C_R2_BW, G_DELAY => C_LAT_DELTA + C_LAT_SQUARE)
        port map (clk => clk, reset => reset, d_in => eps2, d_out => eps2_d);
    expected : entity work.tb_delay
        generic map (G_WIDTH => C_EXP_BW, G_DELAY => C_LAT_DISTANCE)
        port map (clk => clk, reset => reset, d_in => exp_in, d_out => exp_out);

    stimulus : process
        file f        : text open read_mode is "pair_vectors.txt";
        variable l    : line;
        variable seed : t_seed := (7, 8);
        variable pos  : std_logic_vector(C_POS_BW-1 downto 0);
        variable m    : std_logic_vector(C_M_BW-1 downto 0);
        variable e    : std_logic_vector(C_R2_BW-1 downto 0);
        variable vdx, vdy : std_logic_vector(C_DX_BW-1 downto 0);
        variable vr2  : std_logic_vector(C_R2_BW-1 downto 0);
        variable idle : std_logic;
    begin
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        reset <= '0';
        while not endfile(f) loop
            readline(f, l);
            read_vector(l, pos);  xi <= pos;
            read_vector(l, pos);  yi <= pos;
            read_vector(l, pos);  xj <= pos;
            read_vector(l, pos);  yj <= pos;
            read_vector(l, m);
            read_vector(l, e);    eps2 <= e;
            read_vector(l, vdx);  read_vector(l, vdy);  read_vector(l, vr2);
            exp_in   <= '1' & vdx & vdy & vr2;
            valid_in <= '1';
            wait until rising_edge(clk);
            valid_in <= '0';
            exp_in(exp_in'high) <= '0';
            loop
                random_bit(seed, 25, idle);
                exit when idle = '0';
                random_vector(seed, pos);  xj <= pos;       -- smece dok valid nije aktivan
                wait until rising_edge(clk);
            end loop;
        end loop;
        for i in 1 to C_LAT_DISTANCE+3 loop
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
            finish("distance_pipeline_tb", checks, errors);
            wait;
        end if;
        if reset = '0' then
            if valid_out /= exp_out(exp_out'high) then
                errors := errors + 1;
                report "GRESKA: valid_out u pogresnom taktu" severity error;
            elsif valid_out = '1' then
                checks := checks + 1;
                if std_logic_vector(dx) & std_logic_vector(dy) & std_logic_vector(r2)
                   /= exp_out(exp_out'high-1 downto 0) then
                    errors := errors + 1;
                    report "GRESKA: pogresan DX, DY ili R2" severity error;
                end if;
            end if;
        end if;
    end process;
end Test;
