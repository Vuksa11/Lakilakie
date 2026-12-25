----------------------------------------------------------------------------------
-- reciprocal_pipeline_tb: R2 -> INV prema Pajton modelu (pair_vectors.txt). Vektori sadrze
-- i granicu zasicenja, R3 = 0, 1, 255, 256, 257. Proverava se i tacan takt izlaza.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use STD.TEXTIO.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;
use work.tb_pkg.all;

entity reciprocal_pipeline_tb is
end reciprocal_pipeline_tb;

architecture Test of reciprocal_pipeline_tb is
    signal clk       : std_logic := '0';
    signal reset     : std_logic := '1';
    signal r2        : std_logic_vector(C_R2_BW-1 downto 0) := (others => '0');
    signal valid_in  : std_logic := '0';
    signal inv       : unsigned(C_INV_BW-1 downto 0);
    signal valid_out : std_logic;
    signal exp_in, exp_out : std_logic_vector(C_INV_BW downto 0) := (others => '0');
    signal sim_done  : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.reciprocal_pipeline
        port map (clk => clk, reset => reset, r2_in => unsigned(r2), valid_in => valid_in,
                  inv_out => inv, valid_out => valid_out);

    expected : entity work.tb_delay
        generic map (G_WIDTH => C_INV_BW+1, G_DELAY => C_LAT_RECIPROCAL)
        port map (clk => clk, reset => reset, d_in => exp_in, d_out => exp_out);

    stimulus : process
        file f        : text open read_mode is "pair_vectors.txt";
        variable l    : line;
        variable seed : t_seed := (9, 10);
        variable skip : std_logic_vector(4*C_POS_BW+C_M_BW+C_R2_BW+2*C_DX_BW-1 downto 0);
        variable vr2  : std_logic_vector(C_R2_BW-1 downto 0);
        variable vinv : std_logic_vector(C_INV_BW-1 downto 0);
        variable idle : std_logic;
    begin
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        reset <= '0';
        while not endfile(f) loop
            readline(f, l);
            -- preskoci xi yi xj yj mj eps2 dx dy
            for i in 1 to 4 loop
                read_vector(l, skip(C_POS_BW-1 downto 0));
            end loop;
            read_vector(l, skip(C_M_BW-1 downto 0));
            read_vector(l, skip(C_R2_BW-1 downto 0));
            read_vector(l, skip(C_DX_BW-1 downto 0));
            read_vector(l, skip(C_DX_BW-1 downto 0));
            read_vector(l, vr2);
            read_vector(l, vinv);
            r2       <= vr2;
            exp_in   <= '1' & vinv;
            valid_in <= '1';
            wait until rising_edge(clk);
            valid_in <= '0';
            exp_in(exp_in'high) <= '0';
            loop
                random_bit(seed, 25, idle);
                exit when idle = '0';
                random_vector(seed, vr2);  r2 <= vr2;
                wait until rising_edge(clk);
            end loop;
        end loop;
        for i in 1 to C_LAT_RECIPROCAL+3 loop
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
            finish("reciprocal_pipeline_tb", checks, errors);
            wait;
        end if;
        if reset = '0' then
            if valid_out /= exp_out(exp_out'high) then
                errors := errors + 1;
                report "GRESKA: valid_out u pogresnom taktu" severity error;
            elsif valid_out = '1' then
                checks := checks + 1;
                if std_logic_vector(inv) /= exp_out(C_INV_BW-1 downto 0) then
                    errors := errors + 1;
                    report "GRESKA: INV = " & image(std_logic_vector(inv)) & ", ocekivano "
                        & image(exp_out(C_INV_BW-1 downto 0)) severity error;
                end if;
            end if;
        end if;
    end process;
end Test;
