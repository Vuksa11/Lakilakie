----------------------------------------------------------------------------------
-- nbody_accel_full_tb: ceo akcelerator za zadati broj lanaca i nacin prenosa.
--
-- Primeri iz accel_cases.txt (N = 1 .. 64, i N koje nije deljivo sa P) izvode se jedan za
-- drugim bez reseta. Za svaki se proverava:
--   * svako ubrzanje, bit po bit, i tacno jedan upis za svako telo,
--   * broj taktova prema izrazu iz odeljka 16 arhitekture:
--       1 + min(P,N) + ceil(N/P)*N + (C_LAT_LANE + 6) + (broj aktivnih lanaca u
--       poslednjoj rundi - 1)
--   * da done ostaje aktivan i da posle njega nema upisa.
-- Usput se menjaju ulazi n_bodies i eps2, stizu novi impulsi start tokom obrade, start
-- traje dugo, a dva puta stize i reset usred obrade.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use STD.TEXTIO.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;
use work.tb_pkg.all;

entity nbody_accel_full_tb is
    generic (
        G_P        : positive := 4;
        G_SYSTOLIC : boolean  := false
    );
end nbody_accel_full_tb;

architecture Test of nbody_accel_full_tb is
    constant C_A : natural := 10;
    signal clk      : std_logic := '0';
    signal reset    : std_logic := '1';
    signal start    : std_logic := '0';
    signal n_bodies : std_logic_vector(C_A downto 0) := (others => '0');
    signal eps2     : std_logic_vector(C_R2_BW-1 downto 0) := (others => '0');
    signal busy, done : std_logic;
    signal cycles   : std_logic_vector(31 downto 0);
    signal rd_en    : std_logic;
    signal rd_addr  : std_logic_vector(C_A-1 downto 0);
    signal x_word, y_word, m_word : std_logic_vector(31 downto 0);
    signal wr_en    : std_logic;
    signal wr_addr  : std_logic_vector(C_A-1 downto 0);
    signal ax_out, ay_out : std_logic_vector(C_A_BW-1 downto 0);
    -- upis pocetnog stanja kroz port A
    signal load_en  : std_logic := '0';
    signal load_addr : std_logic_vector(C_A-1 downto 0) := (others => '0');
    signal load_x, load_y, load_m : std_logic_vector(31 downto 0) := (others => '0');
    signal sim_done : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    ram_x : entity work.body_ram
        port map (clka => clk, wea => load_en, addra => load_addr, dina => load_x,
                  enb => rd_en, addrb => rd_addr, doutb => x_word);
    ram_y : entity work.body_ram
        port map (clka => clk, wea => load_en, addra => load_addr, dina => load_y,
                  enb => rd_en, addrb => rd_addr, doutb => y_word);
    ram_m : entity work.body_ram
        port map (clka => clk, wea => load_en, addra => load_addr, dina => load_m,
                  enb => rd_en, addrb => rd_addr, doutb => m_word);

    dut : entity work.nbody_accel
        generic map (G_ADDR_BW => C_A, G_P => G_P, G_SYSTOLIC => G_SYSTOLIC)
        port map (clk => clk, reset => reset, start => start, n_bodies => n_bodies, eps2 => eps2,
                  busy => busy, done => done, cycles => cycles, rd_en => rd_en,
                  rd_addr => rd_addr, x_in => x_word(C_POS_BW-1 downto 0),
                  y_in => y_word(C_POS_BW-1 downto 0), m_in => m_word(C_M_BW-1 downto 0),
                  wr_en => wr_en, wr_addr => wr_addr, ax_out => ax_out, ay_out => ay_out);

    process
        file f        : text open read_mode is "accel_cases.txt";
        variable l    : line;
        type t_acc is array (0 to 1023) of std_logic_vector(C_A_BW-1 downto 0);
        type t_count is array (0 to 1023) of natural;
        variable exp_ax, exp_ay : t_acc;
        variable written : t_count;
        variable seed : t_seed := (29, 30);
        variable pos  : std_logic_vector(C_POS_BW-1 downto 0);
        variable m    : std_logic_vector(C_M_BW-1 downto 0);
        variable a    : std_logic_vector(C_A_BW-1 downto 0);
        variable e    : std_logic_vector(C_R2_BW-1 downto 0);
        variable junk : std_logic_vector(C_A downto 0);
        variable noise : std_logic;
        variable n, e_int, addr, rounds, last_active, waited, number : natural := 0;
        variable checks, errors : natural := 0;

        procedure fail(message : string) is
        begin
            errors := errors + 1;
            report "GRESKA (primer " & integer'image(number) & ", N = " & integer'image(n) & "): "
                & message severity error;
        end procedure;

        procedure tick is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;

        procedure give_start is
        begin
            n_bodies <= std_logic_vector(to_unsigned(n, C_A+1));
            eps2     <= e;
            start    <= '0';
            tick;
            start    <= '1';
            tick;
        end procedure;
    begin
        for i in 1 to 4 loop
            tick;
        end loop;
        reset <= '0';
        tick;
        while not endfile(f) loop
            number := number + 1;
            -- jedan primer iz fajla ide pravo u memorije
            readline(f, l);
            read(l, n);
            read(l, e_int);
            e := std_logic_vector(to_unsigned(e_int, C_R2_BW));
            for i in 0 to n-1 loop
                readline(f, l);
                read_vector(l, pos);  load_x <= std_logic_vector(resize(signed(pos), 32));
                read_vector(l, pos);  load_y <= std_logic_vector(resize(signed(pos), 32));
                read_vector(l, m);    load_m <= std_logic_vector(resize(unsigned(m), 32));
                read_vector(l, a);    exp_ax(i) := a;
                read_vector(l, a);    exp_ay(i) := a;
                load_addr <= std_logic_vector(to_unsigned(i, C_A));
                load_en   <= '1';
                tick;
            end loop;
            load_en <= '0';

            -- reset usred obrade; posle njega ne sme da ostane nijedan zaostao rezultat
            if number = 6 or number = 14 then
                give_start;
                for i in 1 to 60 + 5*number loop
                    tick;
                end loop;
                reset <= '1';
                start <= '0';
                tick;
                tick;
                reset <= '0';
                for i in 1 to C_LAT_LANE + 20 loop
                    tick;
                    if wr_en /= '0' or busy /= '0' or done /= '0' then
                        fail("aktivnost posle reseta");
                    end if;
                end loop;
            end if;

            give_start;
            if busy /= '1' or done /= '0' then
                fail("start nije prihvacen");
            end if;
            written := (others => 0);
            waited  := 0;
            while done = '0' and waited < 20000 loop
                -- ulazi koji tokom obrade ne smeju da uticu
                random_vector(seed, junk);     n_bodies <= junk;
                random_bit(seed, 10, noise);   start    <= noise;
                eps2 <= not e;
                if wr_en = '1' then
                    addr   := to_integer(unsigned(wr_addr));
                    checks := checks + 1;
                    if addr >= n then
                        fail("upis na adresu " & integer'image(addr));
                    else
                        written(addr) := written(addr) + 1;
                        if ax_out /= exp_ax(addr) or ay_out /= exp_ay(addr) then
                            fail("telo " & integer'image(addr) & ": ax = " & image(ax_out)
                                & ", ocekivano " & image(exp_ax(addr)));
                        end if;
                    end if;
                end if;
                waited := waited + 1;
                tick;
            end loop;
            if done /= '1' or busy /= '0' then
                fail("obrada nije zavrsena");
            end if;
            for i in 0 to n-1 loop
                if written(i) /= 1 then
                    fail("telo " & integer'image(i) & " upisano " & integer'image(written(i)) & " puta");
                end if;
            end loop;

            -- broj taktova
            rounds      := (n + G_P - 1) / G_P;
            last_active := n - (rounds - 1)*G_P;
            addr        := G_P;
            if n < G_P then
                addr := n;
            end if;
            checks := checks + 1;
            if to_integer(unsigned(cycles)) /= 1 + addr + rounds*n + C_LAT_LANE + 6 + last_active - 1 then
                fail("cycles = " & integer'image(to_integer(unsigned(cycles))));
            end if;

            -- start koji i dalje traje ne pokrece novu obradu
            for i in 1 to 10 loop
                if start = '0' then
                    exit;
                end if;
                tick;
                if done /= '1' or busy /= '0' or wr_en /= '0' then
                    fail("nivo na start je pokrenuo obradu");
                end if;
            end loop;
        end loop;
        finish("nbody_accel_full_tb P=" & integer'image(G_P) & " systolic="
               & boolean'image(G_SYSTOLIC), checks, errors);
        sim_done <= true;
        wait;
    end process;
end Test;
