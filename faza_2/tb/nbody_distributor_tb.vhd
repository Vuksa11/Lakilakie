----------------------------------------------------------------------------------
-- nbody_distributor_tb: razvodjenje i sistolicki prenos, uporedo, za P lanaca.
-- Lanac p mora da dobije isti niz tela i oznaka: posle jednog takta kod razvodjenja, a
-- posle 1 + p taktova kod sistolickog prenosa.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use work.nbody_pkg.all;
use work.tb_pkg.all;

entity nbody_distributor_tb is
    generic (G_P : positive := 4);
end nbody_distributor_tb;

architecture Test of nbody_distributor_tb is
    constant C_A : natural  := 10;
    constant C_W : natural  := 2*C_POS_BW + C_M_BW + 2*C_A + 4;     -- x y m index base oznake
    signal clk      : std_logic := '0';
    signal reset    : std_logic := '1';
    signal body_in  : std_logic_vector(C_W-1 downto 0) := (others => '0');
    signal sim_done : boolean := false;
    type t_errors is array (0 to 2*G_P-1) of natural;
    signal errors, checks : t_errors := (others => 0);
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    modes : for s in 0 to 1 generate
        signal lane_x, lane_y         : std_logic_vector(G_P*C_POS_BW-1 downto 0);
        signal lane_m                 : std_logic_vector(G_P*C_M_BW-1 downto 0);
        signal lane_index, lane_base  : std_logic_vector(G_P*C_A-1 downto 0);
        signal lane_valid, lane_load, lane_first, lane_last : std_logic_vector(G_P-1 downto 0);
    begin
        dut : entity work.nbody_distributor
            generic map (G_ADDR_BW => C_A, G_P => G_P, G_SYSTOLIC => s = 1)
            port map (clk => clk, reset => reset,
                      body_x      => body_in(C_W-1 downto C_W-C_POS_BW),
                      body_y      => body_in(C_W-C_POS_BW-1 downto C_W-2*C_POS_BW),
                      body_m      => body_in(C_M_BW+2*C_A+3 downto 2*C_A+4),
                      body_index  => body_in(2*C_A+3 downto C_A+4),
                      round_base  => body_in(C_A+3 downto 4),
                      body_valid  => body_in(3), load_target => body_in(2),
                      round_first => body_in(1), round_last => body_in(0),
                      lane_x => lane_x, lane_y => lane_y, lane_m => lane_m,
                      lane_index => lane_index, lane_base => lane_base, lane_valid => lane_valid,
                      lane_load => lane_load, lane_first => lane_first, lane_last => lane_last);

        lanes : for p in 0 to G_P-1 generate
            signal got, expected : std_logic_vector(C_W-1 downto 0);
        begin
            got <= lane_x((p+1)*C_POS_BW-1 downto p*C_POS_BW)
                 & lane_y((p+1)*C_POS_BW-1 downto p*C_POS_BW)
                 & lane_m((p+1)*C_M_BW-1 downto p*C_M_BW)
                 & lane_index((p+1)*C_A-1 downto p*C_A) & lane_base((p+1)*C_A-1 downto p*C_A)
                 & lane_valid(p) & lane_load(p) & lane_first(p) & lane_last(p);

            reference : entity work.tb_delay
                generic map (G_WIDTH => C_W, G_DELAY => 1 + s*p)
                port map (clk => clk, reset => reset, d_in => body_in, d_out => expected);

            process(clk)
            begin
                if rising_edge(clk) and reset = '0' then
                    checks(s*G_P+p) <= checks(s*G_P+p) + 1;
                    if got /= expected then
                        errors(s*G_P+p) <= errors(s*G_P+p) + 1;
                    end if;
                end if;
            end process;
        end generate;
    end generate;

    process
        variable seed : t_seed := (25, 26);
        variable v    : std_logic_vector(C_W-1 downto 0);
        variable total_checks, total_errors : natural := 0;
    begin
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        reset <= '0';
        for i in 1 to 1000 loop
            random_vector(seed, v);
            body_in <= v;
            wait until rising_edge(clk);
        end loop;
        for i in errors'range loop
            total_checks := total_checks + checks(i);
            total_errors := total_errors + errors(i);
        end loop;
        finish("nbody_distributor_tb P=" & integer'image(G_P), total_checks, total_errors);
        sim_done <= true;
        wait;
    end process;
end Test;
