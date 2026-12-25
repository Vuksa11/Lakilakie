----------------------------------------------------------------------------------
-- nbody_accumulator_tb: slucajne runde, ukljucujuci runde od jednog para i runde jednu za
-- drugom bez pauze, sa slucajnim taktovima bez podatka usred runde.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.tb_pkg.all;

entity nbody_accumulator_tb is
end nbody_accumulator_tb;

architecture Test of nbody_accumulator_tb is
    constant C_ADDR_BW : natural := 10;
    signal clk          : std_logic := '0';
    signal reset        : std_logic := '1';
    signal cx, cy       : signed(C_C_BW-1 downto 0) := (others => '0');
    signal valid, first, last : std_logic := '0';
    signal index        : std_logic_vector(C_ADDR_BW-1 downto 0) := (others => '0');
    signal sum_x, sum_y : signed(C_C_BW-1 downto 0);
    signal sum_index    : std_logic_vector(C_ADDR_BW-1 downto 0);
    signal sum_valid    : std_logic;
    signal sim_done     : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.nbody_accumulator
        generic map (G_ADDR_BW => C_ADDR_BW)
        port map (clk => clk, reset => reset, cx_in => cx, cy_in => cy, valid_in => valid,
                  first_in => first, last_in => last, target_index => index,
                  sum_x => sum_x, sum_y => sum_y, sum_index => sum_index, sum_valid => sum_valid);

    process
        variable seed  : t_seed := (15, 16);
        variable v     : std_logic_vector(C_C_BW-6 downto 0);     -- da zbir ne izadje iz opsega
        variable idx   : std_logic_vector(C_ADDR_BW-1 downto 0);
        variable idle  : std_logic;
        variable n     : natural;
        variable tx, ty, vx, vy : signed(C_C_BW-1 downto 0);
        variable checks, errors : natural := 0;

        -- jedan takt; posle njega se proverava da li je zbir objavljen kada treba
        procedure step(expect : boolean) is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
            checks := checks + 1;
            if expect then
                if sum_valid /= '1' or sum_x /= tx or sum_y /= ty or sum_index /= idx then
                    errors := errors + 1;
                    report "GRESKA: pogresan zbir runde" severity error;
                end if;
            elsif sum_valid /= '0' then
                errors := errors + 1;
                report "GRESKA: sum_valid bez poslednjeg para" severity error;
            end if;
        end procedure;
    begin
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        wait for 1 ns;
        reset <= '0';
        for r in 1 to 400 loop
            random_natural(seed, 0, 3, n);
            if n = 0 then
                n := 1;                                 -- prvi par je i poslednji
            else
                random_natural(seed, 2, 30, n);
            end if;
            random_vector(seed, idx);
            for j in 1 to n loop
                random_bit(seed, 20, idle);
                while idle = '1' loop                   -- pauza sa smecem na ulazima
                    valid <= '0';
                    random_vector(seed, v);  cx <= resize(signed(v), C_C_BW);
                    random_bit(seed, 50, idle);  first <= idle;
                    random_bit(seed, 50, idle);  last  <= idle;
                    step(false);
                    random_bit(seed, 20, idle);
                end loop;
                random_vector(seed, v);  vx := resize(signed(v), C_C_BW);
                random_vector(seed, v);  vy := resize(signed(v), C_C_BW);
                cx    <= vx;
                cy    <= vy;
                valid <= '1';
                index <= idx;
                if j = 1 then
                    first <= '1';  tx := vx;       ty := vy;
                else
                    first <= '0';  tx := tx + vx;  ty := ty + vy;
                end if;
                if j = n then
                    last <= '1';
                else
                    last <= '0';
                end if;
                step(j = n);
            end loop;
        end loop;
        finish("nbody_accumulator_tb", checks, errors);
        sim_done <= true;
        wait;
    end process;
end Test;
