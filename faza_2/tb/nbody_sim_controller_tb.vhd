----------------------------------------------------------------------------------
-- nbody_sim_controller_tb: redosled poziva akceleratora i integratora.
--
-- Umesto pravih modula koriste se zamene koje odgovaraju sa slucajnim kasnjenjem i cija
-- oznaka done ostaje '1' do sledeceg starta. Ocekivani redosled, za K koraka:
--   rezim 0: A          rezim 1: A, pa K puta (kick, drift, A, kick)
-- odnosno (kick+drift, A, kick) kada je G_COMBINED_PASS = true.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_integ_pkg.all;
use work.tb_pkg.all;

entity nbody_sim_controller_tb is
    generic (G_COMBINED_PASS : boolean := false);
end nbody_sim_controller_tb;

architecture Test of nbody_sim_controller_tb is
    constant C_A : natural := 10;
    signal clk          : std_logic := '0';
    signal reset        : std_logic := '1';
    signal start, mode  : std_logic := '0';
    signal k_steps      : std_logic_vector(C_K_STEPS_BW-1 downto 0) := (others => '0');
    signal n_bodies     : std_logic_vector(C_A downto 0) := (others => '0');
    signal eps2         : std_logic_vector(C_R2_BW-1 downto 0) := (others => '0');
    signal busy, done   : std_logic;
    signal cycles       : std_logic_vector(31 downto 0);
    signal n_latched    : std_logic_vector(C_A downto 0);
    signal eps2_latched : std_logic_vector(C_R2_BW-1 downto 0);
    signal starts, busies, dones : std_logic_vector(0 to 1) := "00";    -- 0: akcelerator, 1: integrator
    signal integ_pass, mem_owner : std_logic_vector(1 downto 0);
    signal accel_cycles : std_logic_vector(31 downto 0) := (others => '0');
    signal sim_done     : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.nbody_sim_controller
        generic map (G_ADDR_BW => C_A, G_COMBINED_PASS => G_COMBINED_PASS)
        port map (clk => clk, reset => reset, start => start, mode => mode, k_steps => k_steps,
                  n_bodies => n_bodies, eps2 => eps2, busy => busy, done => done, cycles => cycles,
                  n_latched => n_latched, eps2_latched => eps2_latched,
                  accel_start => starts(0), accel_busy => busies(0), accel_done => dones(0),
                  accel_cycles => accel_cycles, integ_start => starts(1), integ_pass => integ_pass,
                  integ_busy => busies(1), integ_done => dones(1), mem_owner => mem_owner);

    -- zamene za akcelerator i integrator
    stand_ins : for u in 0 to 1 generate
        process
            variable seed : t_seed := (41 + u, 42);
            variable t    : natural;
        begin
            wait until rising_edge(clk) and starts(u) = '1';
            random_natural(seed, 0, 2, t);              -- busy moze i da zakasni
            for i in 1 to t loop
                wait until rising_edge(clk);
            end loop;
            busies(u) <= '1';
            dones(u)  <= '0';
            random_natural(seed, 1, 25, t);
            for i in 1 to t loop
                wait until rising_edge(clk);
            end loop;
            if u = 0 then
                accel_cycles <= std_logic_vector(to_unsigned(t*1000 + 7, 32));
            end if;
            busies(u) <= '0';
            dones(u)  <= '1';
        end process;
    end generate;

    process
        variable seed : t_seed := (43, 44);
        variable checks, errors : natural := 0;
        variable k, busy_count, calls : natural;
        variable vm, noise : std_logic;
        variable vn   : std_logic_vector(C_A downto 0);
        variable ve   : std_logic_vector(C_R2_BW-1 downto 0);
        variable junk : std_logic_vector(C_K_STEPS_BW-1 downto 0);

        procedure check(ok : boolean; message : string) is
        begin
            checks := checks + 1;
            if not ok then
                errors := errors + 1;
                report "GRESKA (rezim " & std_logic'image(vm) & ", K = " & integer'image(k) & "): "
                    & message severity error;
            end if;
        end procedure;

        procedure tick is
        begin
            random_bit(seed, 20, noise);  start <= noise;       -- tokom obrade nema uticaja
            random_vector(seed, junk);    k_steps <= junk;
            mode <= junk(3);
            wait until rising_edge(clk);
            wait for 1 ns;
            if busy = '1' then
                busy_count := busy_count + 1;
            end if;
            check(busies /= "11", "akcelerator i integrator rade istovremeno");
            if busies(0) = '1' then
                check(mem_owner = C_OWNER_ACCEL, "port nije dodeljen akceleratoru");
            end if;
            if busies(1) = '1' then
                check(mem_owner = C_OWNER_INTEG, "port nije dodeljen integratoru");
            end if;
        end procedure;

        -- sledeci poziv mora da bude bas ovaj; vraca se kada modul javi kraj
        procedure expect_call(u : natural; pass : std_logic_vector(1 downto 0)) is
            variable waited : natural := 0;
        begin
            while starts = "00" and waited < 20 loop
                tick;
                waited := waited + 1;
            end loop;
            calls := calls + 1;
            check(starts(u) = '1' and starts(1-u) = '0', "pogresan modul, poziv "
                  & integer'image(calls));
            check(u = 0 or integ_pass = pass, "pogresna vrsta prolaza, poziv " & integer'image(calls));
            check(n_latched = vn and eps2_latched = ve, "parametri nisu zakljucani");
            tick;
            check(starts = "00", "start podredjenog modula traje duze od takta");
            while busies(u) = '0' loop
                tick;
                check(starts = "00", "nov poziv pre nego sto je prethodni poceo");
            end loop;
            while busies(u) = '1' loop
                check(starts = "00" and done = '0', "nov poziv pre kraja prethodnog");
                tick;
            end loop;
        end procedure;
    begin
        k  := 0;
        vm := '0';
        for i in 1 to 3 loop
            wait until rising_edge(clk);
        end loop;
        wait for 1 ns;
        reset <= '0';
        for run in 1 to 60 loop
            random_bit(seed, 70, vm);
            random_natural(seed, 0, 5, k);              -- i K = 0: samo pocetna ubrzanja
            random_vector(seed, vn);
            random_vector(seed, ve);
            start <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;
            mode     <= vm;
            k_steps  <= std_logic_vector(to_unsigned(k, C_K_STEPS_BW));
            n_bodies <= vn;
            eps2     <= ve;
            start    <= '1';
            wait until rising_edge(clk);
            wait for 1 ns;
            busy_count := 1;
            calls      := 0;
            check(busy = '1' and done = '0', "start nije prihvacen");
            n_bodies <= not vn;
            eps2     <= not ve;

            expect_call(0, "00");
            if vm = '1' then
                for s in 1 to k loop
                    if G_COMBINED_PASS then
                        expect_call(1, C_PASS_KICK_DRIFT);
                    else
                        expect_call(1, C_PASS_KICK);
                        expect_call(1, C_PASS_DRIFT);
                    end if;
                    expect_call(0, "00");
                    expect_call(1, C_PASS_KICK);
                end loop;
            end if;
            tick;
            check(busy = '0' and done = '1' and mem_owner = C_OWNER_NONE, "kraj nije javljen");
            if vm = '0' then
                check(cycles = accel_cycles, "cycles u rezimu 0 nije broj taktova akceleratora");
            else
                check(unsigned(cycles) = busy_count, "cycles u rezimu 1 nije trajanje poziva");
            end if;
        end loop;
        finish("nbody_sim_controller_tb spojeni_prolaz=" & boolean'image(G_COMBINED_PASS),
               checks, errors);
        sim_done <= true;
        wait;
    end process;
end Test;
