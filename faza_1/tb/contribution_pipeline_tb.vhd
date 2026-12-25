----------------------------------------------------------------------------------
-- contribution_pipeline_tb: INV, M, DX, DY -> CX, CY prema Pajton modelu
-- (pair_vectors.txt). Proverava se i tacan takt izlaza.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use STD.TEXTIO.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;
use work.tb_pkg.all;

entity contribution_pipeline_tb is
end contribution_pipeline_tb;

architecture Test of contribution_pipeline_tb is
    signal clk       : std_logic := '0';
    signal reset     : std_logic := '1';
    signal inv       : std_logic_vector(C_INV_BW-1 downto 0) := (others => '0');
    signal m         : std_logic_vector(C_M_BW-1 downto 0) := (others => '0');
    signal dx, dy    : std_logic_vector(C_DX_BW-1 downto 0) := (others => '0');
    signal valid_in  : std_logic := '0';
    signal cx, cy    : signed(C_C_BW-1 downto 0);
    signal valid_out : std_logic;
    signal exp_in, exp_out : std_logic_vector(2*C_C_BW downto 0) := (others => '0');
    signal sim_done  : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.contribution_pipeline
        port map (clk => clk, reset => reset, inv_in => unsigned(inv), m_in => unsigned(m),
                  dx_in => signed(dx), dy_in => signed(dy), valid_in => valid_in,
                  cx_out => cx, cy_out => cy, valid_out => valid_out);

    expected : entity work.tb_delay
        generic map (G_WIDTH => 2*C_C_BW+1, G_DELAY => C_LAT_CONTRIBUTION)
        port map (clk => clk, reset => reset, d_in => exp_in, d_out => exp_out);

    stimulus : process
        file f        : text open read_mode is "pair_vectors.txt";
        variable l    : line;
        variable seed : t_seed := (13, 14);
        variable pos  : std_logic_vector(C_POS_BW-1 downto 0);
        variable vm   : std_logic_vector(C_M_BW-1 downto 0);
        variable vr2  : std_logic_vector(C_R2_BW-1 downto 0);
        variable vdx, vdy : std_logic_vector(C_DX_BW-1 downto 0);
        variable vinv : std_logic_vector(C_INV_BW-1 downto 0);
        variable vcx, vcy : std_logic_vector(C_C_BW-1 downto 0);
        variable idle : std_logic;
    begin
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        reset <= '0';
        while not endfile(f) loop
            readline(f, l);
            for i in 1 to 4 loop
                read_vector(l, pos);
            end loop;
            read_vector(l, vm);    read_vector(l, vr2);
            read_vector(l, vdx);   read_vector(l, vdy);
            read_vector(l, vr2);   read_vector(l, vinv);
            read_vector(l, vcx);   read_vector(l, vcy);
            m        <= vm;
            inv      <= vinv;
            dx       <= vdx;
            dy       <= vdy;
            exp_in   <= '1' & vcx & vcy;
            valid_in <= '1';
            wait until rising_edge(clk);
            valid_in <= '0';
            exp_in(exp_in'high) <= '0';
            loop
                random_bit(seed, 25, idle);
                exit when idle = '0';
                random_vector(seed, vinv);  inv <= vinv;
                random_vector(seed, vdx);   dx  <= vdx;
                wait until rising_edge(clk);
            end loop;
        end loop;
        for i in 1 to C_LAT_CONTRIBUTION+3 loop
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
            finish("contribution_pipeline_tb", checks, errors);
            wait;
        end if;
        if reset = '0' then
            if valid_out /= exp_out(exp_out'high) then
                errors := errors + 1;
                report "GRESKA: valid_out u pogresnom taktu" severity error;
            elsif valid_out = '1' then
                checks := checks + 1;
                if std_logic_vector(cx) & std_logic_vector(cy) /= exp_out(2*C_C_BW-1 downto 0) then
                    errors := errors + 1;
                    report "GRESKA: pogresan CX ili CY" severity error;
                end if;
            end if;
        end if;
    end process;
end Test;
