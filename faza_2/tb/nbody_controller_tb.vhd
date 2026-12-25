----------------------------------------------------------------------------------
-- nbody_controller_tb: redosled zahteva za svako N od 1 do 2^G_ADDR_BW.
--
-- Referenca su obicne petlje iz tacke 8 arhitekture. Zahtevi moraju da izlaze u svakom
-- taktu, bez ijedne pauze. Proveravaju se i: rd_en u oba takta citanja, trenutak kada se
-- postavljaju done i busy, brojac cycles, zakljucavanje parametara, start koji traje dugo ili
-- stize usred obrade, kao i reset usred obrade.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;
use work.tb_pkg.all;

entity nbody_controller_tb is
    generic (
        G_ADDR_BW : natural  := 5;
        G_P       : positive := 3
    );
end nbody_controller_tb;

architecture Test of nbody_controller_tb is
    signal clk          : std_logic := '0';
    signal reset        : std_logic := '1';
    signal start        : std_logic := '0';
    signal n_bodies     : std_logic_vector(G_ADDR_BW downto 0) := (others => '0');
    signal eps2         : std_logic_vector(C_R2_BW-1 downto 0) := (others => '0');
    signal write_commit : std_logic := '0';
    signal n_latched    : std_logic_vector(G_ADDR_BW downto 0);
    signal eps2_latched : std_logic_vector(C_R2_BW-1 downto 0);
    signal rd_en        : std_logic;
    signal rd_addr      : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal request_valid, load_target, round_first, round_last : std_logic;
    signal round_base   : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal busy, done   : std_logic;
    signal cycles       : std_logic_vector(31 downto 0);
    signal sim_done     : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.nbody_controller
        generic map (G_ADDR_BW => G_ADDR_BW, G_P => G_P)
        port map (clk => clk, reset => reset, start => start, n_bodies => n_bodies, eps2 => eps2,
                  write_commit => write_commit, n_latched => n_latched,
                  eps2_latched => eps2_latched, rd_en => rd_en, rd_addr => rd_addr,
                  request_valid => request_valid, load_target => load_target,
                  round_base => round_base, round_first => round_first, round_last => round_last,
                  busy => busy, done => done, cycles => cycles);

    process
        variable seed : t_seed := (21, 22);
        variable checks, errors : natural := 0;
        variable n, base, writes, busy_count, pause : natural;
        variable e    : std_logic_vector(C_R2_BW-1 downto 0);
        variable junk : std_logic_vector(G_ADDR_BW downto 0);
        variable noise, prev_valid : std_logic;

        procedure check(ok : boolean; message : string) is
        begin
            checks := checks + 1;
            if not ok then
                errors := errors + 1;
                report "GRESKA (N = " & integer'image(n) & "): " & message severity error;
            end if;
        end procedure;

        -- Jedan takt. Pre ivice se menjaju ulazi koji tokom obrade ne smeju da uticu, a posle
        -- nje se proverava ono sto vazi u svakom taktu obrade.
        procedure tick(commit : std_logic) is
        begin
            write_commit <= commit;
            random_bit(seed, 30, noise);   start    <= noise;
            random_vector(seed, junk);     n_bodies <= junk;
            prev_valid := request_valid;
            wait until rising_edge(clk);
            wait for 1 ns;
            write_commit <= '0';
            if busy = '1' then
                busy_count := busy_count + 1;
            end if;
            check((request_valid = '0' and prev_valid = '0') or rd_en = '1',
                  "rd_en nije aktivan u oba takta citanja");
            check(unsigned(n_latched) = n and eps2_latched = e, "parametri nisu zakljucani");
        end procedure;

        -- sledeci zahtev mora da bude bas ovaj, u ovom taktu
        procedure expect_request(addr : natural; load, first, last : boolean) is
        begin
            check(request_valid = '1' and unsigned(rd_addr) = addr and unsigned(round_base) = base
                  and (load_target = '1') = load and (round_first = '1') = first
                  and (round_last = '1') = last and busy = '1' and done = '0',
                  "pogresan zahtev, ocekivana adresa " & integer'image(addr));
        end procedure;

        procedure begin_run is
        begin
            n_bodies <= std_logic_vector(to_unsigned(n, G_ADDR_BW+1));
            random_vector(seed, e);
            eps2     <= e;
            start    <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;
            start    <= '1';
            busy_count := 0;
            wait until rising_edge(clk);
            wait for 1 ns;
            busy_count := 1;                        -- prvi takt sa busy = '1' (INIT)
            check(busy = '1' and done = '0' and request_valid = '0', "start nije prihvacen");
            eps2     <= not e;
        end procedure;
    begin
        n := 0;
        for i in 1 to 3 loop
            wait until rising_edge(clk);
        end loop;
        wait for 1 ns;
        reset <= '0';
        wait until rising_edge(clk);
        wait for 1 ns;
        check(busy = '0' and done = '0' and request_valid = '0' and rd_en = '0', "stanje posle reseta");

        for size in natural range 1 to 2**G_ADDR_BW loop
            n := size;

            -- reset usred obrade: posle njega modul mora da krene ispocetka
            if n mod 7 = 3 then
                begin_run;
                for i in 1 to 2*n loop
                    tick('0');
                end loop;
                reset <= '1';
                start <= '1';                       -- start koji traje kroz reset nije nova ivica
                wait until rising_edge(clk);
                wait until rising_edge(clk);
                wait for 1 ns;
                reset <= '0';
                for i in 1 to 3 loop
                    wait until rising_edge(clk);
                    wait for 1 ns;
                    check(busy = '0' and done = '0' and request_valid = '0', "reset usred obrade");
                end loop;
            end if;

            begin_run;
            tick('0');                              -- INIT -> LOAD
            check(request_valid = '0', "zahtev pre vremena");
            base   := 0;
            writes := 0;
            -- punjenje ciljeva prve runde
            for i in 0 to G_P-1 loop
                if i < n then
                    tick('0');
                    expect_request(i, true, false, false);
                end if;
            end loop;
            -- runde; rezultati ranijih rundi vec stizu tokom kasnijih
            while base < n loop
                for j in 0 to n-1 loop
                    if base > 0 and writes < base and j < G_P then
                        tick('1');
                        writes := writes + 1;
                    else
                        tick('0');
                    end if;
                    expect_request(j, false, j = 0, j = n-1);
                end loop;
                base := base + G_P;
            end loop;
            -- praznjenje: rezultat poslednje runde stize najranije C_LAT_LANE taktova posle
            -- poslednjeg zahteva, a preostali upisi imaju slucajne razmake
            for i in 1 to C_LAT_LANE loop
                tick('0');
                check(request_valid = '0' and busy = '1' and done = '0', "praznjenje");
            end loop;
            while writes < n loop
                random_natural(seed, 0, 3, pause);
                for i in 1 to pause loop
                    tick('0');
                    check(request_valid = '0' and busy = '1' and done = '0', "praznjenje");
                end loop;
                tick('1');
                writes := writes + 1;
                check(request_valid = '0', "zahtev posle poslednje runde");
                if writes < n then
                    check(busy = '1' and done = '0', "obrada zavrsena pre poslednjeg upisa");
                end if;
            end loop;
            check(busy = '0' and done = '1', "obrada nije zavrsena posle poslednjeg upisa");
            check(unsigned(cycles) = busy_count, "cycles nije broj taktova obrade");
            -- done ostaje aktivan, a nivo na start ne pokrece novu obradu
            start <= '1';
            wait until rising_edge(clk);
            wait for 1 ns;
            if busy = '1' then                      -- to je bila nova ivica: prekini je resetom
                reset <= '1';
                wait until rising_edge(clk);
                wait for 1 ns;
                reset <= '0';
            else
                for i in 1 to 5 loop
                    wait until rising_edge(clk);
                    wait for 1 ns;
                    check(done = '1' and busy = '0' and unsigned(cycles) = busy_count,
                          "done ili cycles nisu ostali do sledeceg starta");
                end loop;
            end if;
        end loop;
        finish("nbody_controller_tb P=" & integer'image(G_P), checks, errors);
        sim_done <= true;
        wait;
    end process;
end Test;
