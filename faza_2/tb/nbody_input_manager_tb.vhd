----------------------------------------------------------------------------------
-- nbody_input_manager_tb: parovi koje dobija svaki od P lanaca, za svako N do 2^A.
--
-- Test glumi kontroler i memoriju: salje min(P, N) ciljeva, pa sve runde. Lanac p u rundi
-- i_base mora da dobije parove (i, j) za i = i_base + p, sa pravim koordinatama, a ako je
-- i >= N, nijedan par. Obrade idu jedna za drugom bez reseta, pa bi se videla i oznaka valid
-- zaostala od prethodne. Izmedju tela su ponekad pauze sa smecem na ulazima.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.tb_pkg.all;

entity nbody_input_manager_tb is
    generic (
        G_ADDR_BW : natural  := 4;
        G_P       : positive := 3
    );
end nbody_input_manager_tb;

architecture Test of nbody_input_manager_tb is
    signal clk        : std_logic := '0';
    signal reset      : std_logic := '1';
    signal n_bodies   : std_logic_vector(G_ADDR_BW downto 0) := (others => '0');
    signal x, y       : std_logic_vector(C_POS_BW-1 downto 0) := (others => '0');
    signal m          : std_logic_vector(C_M_BW-1 downto 0) := (others => '0');
    signal index, base : std_logic_vector(G_ADDR_BW-1 downto 0) := (others => '0');
    signal valid, load, first, last : std_logic := '0';
    type t_pos is array (0 to G_P-1) of signed(C_POS_BW-1 downto 0);
    type t_m   is array (0 to G_P-1) of unsigned(C_M_BW-1 downto 0);
    type t_i   is array (0 to G_P-1) of std_logic_vector(G_ADDR_BW-1 downto 0);
    signal xi, yi, xj, yj : t_pos;
    signal mj         : t_m;
    signal target     : t_i;
    signal pair_valid, pair_first, pair_last : std_logic_vector(0 to G_P-1);
    signal sim_done   : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    lanes : for p in 0 to G_P-1 generate
        dut : entity work.nbody_input_manager
            generic map (G_ADDR_BW => G_ADDR_BW, G_P => G_P, G_LANE_ID => p)
            port map (clk => clk, reset => reset, n_bodies => n_bodies, body_x => x, body_y => y,
                      body_m => m, body_index => index, round_base => base, body_valid => valid,
                      load_target => load, round_first => first, round_last => last,
                      xi => xi(p), yi => yi(p), xj => xj(p), yj => yj(p), mj => mj(p),
                      pair_valid => pair_valid(p), pair_first => pair_first(p),
                      pair_last => pair_last(p), target_index => target(p));
    end generate;

    process
        variable seed : t_seed := (27, 28);
        variable checks, errors : natural := 0;
        variable n, b, i : natural;
        variable idle : std_logic;
        variable junk : std_logic_vector(C_POS_BW-1 downto 0);

        -- polozaj i masa tela zavise i od N, da se vidi podatak zaostao iz prosle obrade
        function px(k, size : natural) return signed is
        begin
            return to_signed(k*271 - size*1009, C_POS_BW);
        end function;
        function py(k, size : natural) return signed is
        begin
            return to_signed(size*733 - k*389, C_POS_BW);
        end function;

        procedure pauses is
        begin
            loop
                random_bit(seed, 15, idle);
                exit when idle = '0';
                valid <= '0';
                random_vector(seed, junk);  x <= junk;
                random_bit(seed, 50, idle); load <= idle;
                random_bit(seed, 50, idle); last <= idle;
                wait for 1 ns;
                for p in 0 to G_P-1 loop
                    if pair_valid(p) /= '0' then
                        errors := errors + 1;
                        report "GRESKA: par tokom pauze" severity error;
                    end if;
                end loop;
                wait until rising_edge(clk);
                wait for 1 ns;
            end loop;
        end procedure;

        procedure present(k : natural; is_load, is_first, is_last : std_logic) is
        begin
            pauses;
            x     <= std_logic_vector(px(k, n));
            y     <= std_logic_vector(py(k, n));
            m     <= std_logic_vector(to_unsigned(k*4097 + n, C_M_BW));
            index <= std_logic_vector(to_unsigned(k, G_ADDR_BW));
            base  <= std_logic_vector(to_unsigned(b, G_ADDR_BW));
            valid <= '1';
            load  <= is_load;
            first <= is_first;
            last  <= is_last;
            wait for 1 ns;                          -- izlazi su kombinacioni
        end procedure;
    begin
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        wait for 1 ns;
        reset <= '0';
        for repeat in 0 to 1 loop
            for size in natural range 1 to 2**G_ADDR_BW loop
                -- drugi put opadajuce N, pa mala obrada dolazi posle velike
                if repeat = 0 then
                    n := size;
                else
                    n := 2**G_ADDR_BW + 1 - size;
                end if;
                n_bodies <= std_logic_vector(to_unsigned(n, G_ADDR_BW+1));
                b := 0;
                for k in 0 to G_P-1 loop
                    if k < n then
                        present(k, '1', '0', '0');
                        for p in 0 to G_P-1 loop
                            if pair_valid(p) /= '0' then
                                errors := errors + 1;
                                report "GRESKA: par tokom punjenja" severity error;
                            end if;
                        end loop;
                        wait until rising_edge(clk);
                        wait for 1 ns;
                    end if;
                end loop;
                while b < n loop
                    for j in 0 to n-1 loop
                        if j = 0 and j = n-1 then
                            present(j, '0', '1', '1');
                        elsif j = 0 then
                            present(j, '0', '1', '0');
                        elsif j = n-1 then
                            present(j, '0', '0', '1');
                        else
                            present(j, '0', '0', '0');
                        end if;
                        for p in 0 to G_P-1 loop
                            i := b + p;
                            checks := checks + 1;
                            if i >= n then
                                if pair_valid(p) /= '0' then
                                    errors := errors + 1;
                                    report "GRESKA: lanac bez cilja daje par" severity error;
                                end if;
                            elsif pair_valid(p) /= '1' or xi(p) /= px(i, n) or yi(p) /= py(i, n)
                                or xj(p) /= px(j, n) or yj(p) /= py(j, n)
                                or mj(p) /= j*4097 + n or unsigned(target(p)) /= i
                                or pair_first(p) /= first or pair_last(p) /= last then
                                errors := errors + 1;
                                report "GRESKA: N = " & integer'image(n) & ", par ("
                                    & integer'image(i) & ", " & integer'image(j) & ")" severity error;
                            end if;
                        end loop;
                        wait until rising_edge(clk);
                        wait for 1 ns;
                    end loop;
                    b := b + G_P;
                end loop;
                valid <= '0';
            end loop;
        end loop;
        finish("nbody_input_manager_tb P=" & integer'image(G_P), checks, errors);
        sim_done <= true;
        wait;
    end process;
end Test;
