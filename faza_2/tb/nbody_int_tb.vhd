----------------------------------------------------------------------------------
-- nbody_int_tb: testbench za nadogradnju iz odeljka 6.2 (integracija u hardveru).
--
-- Napisan je po uzoru na dati nbody_tb, ali testira ceo sistem sa prosirenim omotacem:
-- sedam blok memorija i GPIO registri, kojima test pristupa istim redosledom kao notebook
-- nbody_pynq.ipynb. Potrebni fajlovi (generise ih nbody_model.ipynb, odeljci 4 i 7, za isto N):
--   x_init.dat, y_init.dat, m_init.dat, vx_init.dat, vy_init.dat : pocetno stanje
--   int_params.txt                     : N, eps2 i K (dekadno, po jedna vrednost u liniji)
--   int_expected.txt                   : stanje posle K koraka (adresa x y vx vy m, dekadno)
--   ax_expected.txt, ay_expected.txt   : ubrzanja za pocetne polozaje (rezim 0)
--   int_acc_expected.txt               : ubrzanja posle K koraka (adresa ax ay, dekadno).
--       Ovaj fajl notebook ne pravi, vec python/make_vectors.py; ako ga nema, deo provere
--       koji ga koristi se preskace, uz poruku.
--
-- Redosled: rezim 0, zatim rezim 1 sa K koraka, pa ponovo rezim 0 iz pocetnog stanja.
-- Posle svakog poziva proverava se sadrzaj svih sedam memorija, i iza N-tog tela.
----------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;

entity nbody_int_tb is
    generic (
        G_P             : positive := 1;
        G_SYSTOLIC      : boolean  := false;
        G_BLOCK_SIZE    : positive := 16;
        G_COMBINED_PASS : boolean  := false;
        -- broj reci koje test upisuje i proverava u svakoj memoriji; manje od 1024 samo
        -- ubrzava simulaciju, a mora da bude vece od N
        G_WORDS         : positive := 1024
    );
end nbody_int_tb;

architecture Test of nbody_int_tb is
    constant C_CLK_PERIOD : time := 10 ns;
    constant C_TIMEOUT    : time := 200 ms;

    -- redni brojevi memorija
    constant X : natural := 0;   constant Y : natural := 1;   constant M : natural := 2;
    constant VX : natural := 3;  constant VY : natural := 4;
    constant AX : natural := 5;  constant AY : natural := 6;

    subtype t_word is std_logic_vector(31 downto 0);
    type t_words is array (0 to 6) of t_word;
    type t_we is array (0 to 6) of std_logic_vector(3 downto 0);
    type t_content is array (0 to 1023) of t_word;
    type t_contents is array (0 to 6) of t_content;

    signal clk      : std_logic := '1';
    signal resetn   : std_logic := '0';
    signal gpio_ctrl, gpio_n, gpio_eps2 : t_word := (others => '0');
    signal gpio_status, gpio_cycles : t_word;
    signal b_clk, b_rst, b_en : std_logic_vector(0 to 6);
    signal b_we     : t_we;
    signal b_addr, b_din, b_dout : t_words;
    signal cpu_we   : std_logic_vector(0 to 6) := (others => '0');
    signal cpu_addr : std_logic_vector(9 downto 0) := (others => '0');
    signal cpu_din  : t_words := (others => (others => '0'));
    signal cpu_dout : t_words;
    signal sim_done : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.nbody_bd_wrapper
        generic map (G_ADDR_BW => 10, G_P => G_P, G_SYSTOLIC => G_SYSTOLIC,
                     G_BLOCK_SIZE => G_BLOCK_SIZE, G_COMBINED_PASS => G_COMBINED_PASS)
        port map (
            clk => clk, resetn => resetn, gpio_ctrl => gpio_ctrl, gpio_n => gpio_n,
            gpio_eps2 => gpio_eps2, gpio_status => gpio_status, gpio_cycles => gpio_cycles,
            bram_x_clk => b_clk(X), bram_x_rst => b_rst(X), bram_x_en => b_en(X),
            bram_x_we => b_we(X), bram_x_addr => b_addr(X), bram_x_din => b_din(X),
            bram_x_dout => b_dout(X),
            bram_y_clk => b_clk(Y), bram_y_rst => b_rst(Y), bram_y_en => b_en(Y),
            bram_y_we => b_we(Y), bram_y_addr => b_addr(Y), bram_y_din => b_din(Y),
            bram_y_dout => b_dout(Y),
            bram_m_clk => b_clk(M), bram_m_rst => b_rst(M), bram_m_en => b_en(M),
            bram_m_we => b_we(M), bram_m_addr => b_addr(M), bram_m_din => b_din(M),
            bram_m_dout => b_dout(M),
            bram_ax_clk => b_clk(AX), bram_ax_rst => b_rst(AX), bram_ax_en => b_en(AX),
            bram_ax_we => b_we(AX), bram_ax_addr => b_addr(AX), bram_ax_din => b_din(AX),
            bram_ax_dout => b_dout(AX),
            bram_ay_clk => b_clk(AY), bram_ay_rst => b_rst(AY), bram_ay_en => b_en(AY),
            bram_ay_we => b_we(AY), bram_ay_addr => b_addr(AY), bram_ay_din => b_din(AY),
            bram_ay_dout => b_dout(AY),
            bram_vx_clk => b_clk(VX), bram_vx_rst => b_rst(VX), bram_vx_en => b_en(VX),
            bram_vx_we => b_we(VX), bram_vx_addr => b_addr(VX), bram_vx_din => b_din(VX),
            bram_vx_dout => b_dout(VX),
            bram_vy_clk => b_clk(VY), bram_vy_rst => b_rst(VY), bram_vy_en => b_en(VY),
            bram_vy_we => b_we(VY), bram_vy_addr => b_addr(VY), bram_vy_din => b_din(VY),
            bram_vy_dout => b_dout(VY));

    memories : for i in 0 to 6 generate
        mem : entity work.bram_model
            port map (clk => clk, a_we => cpu_we(i), a_addr => cpu_addr, a_din => cpu_din(i),
                      a_dout => cpu_dout(i), b_en => b_en(i), b_we => b_we(i), b_addr => b_addr(i),
                      b_din => b_din(i), b_dout => b_dout(i));
    end generate;

    main : process
        variable initial, expected : t_contents;
        variable l        : line;
        variable n, eps2, k, errors, checked : integer := 0;
        variable cycles_accel, cycles_integ : integer;
        variable has_acc  : boolean;

        impure function read_words(fname : string; count : integer) return t_content is
            file f : text;
            variable fl  : line;
            variable b   : bit_vector(31 downto 0);
            variable res : t_content := (others => (others => '0'));
        begin
            file_open(f, fname, read_mode);
            for i in 0 to count-1 loop
                readline(f, fl);
                read(fl, b);
                res(i) := to_stdlogicvector(b);
            end loop;
            file_close(f);
            return res;
        end function;

        procedure tick(count : natural) is
        begin
            for i in 1 to count loop
                wait until rising_edge(clk);
            end loop;
        end procedure;

        -- procesor upisuje pocetno stanje; u ax i ay ide prepoznatljiv sadrzaj
        procedure load is
        begin
            for i in 0 to G_WORDS-1 loop
                cpu_addr <= std_logic_vector(to_unsigned(i, 10));
                for j in 0 to 6 loop
                    cpu_din(j) <= initial(j)(i);
                end loop;
                cpu_we <= (others => '1');
                tick(1);
            end loop;
            cpu_we <= (others => '0');
        end procedure;

        -- isti redosled upisa u registre kao u notebook-u za plocu
        procedure run(mode : std_logic; steps : natural; cycles : out integer) is
            variable ctrl : t_word;
        begin
            gpio_n     <= std_logic_vector(to_unsigned(n, 32));
            gpio_eps2  <= std_logic_vector(to_unsigned(eps2, 32));
            ctrl       := std_logic_vector(to_unsigned(steps, 16)) & X"0000";
            ctrl(1)    := mode;
            gpio_ctrl  <= ctrl;
            tick(10);
            ctrl(0)    := '1';
            gpio_ctrl  <= ctrl;
            tick(10);
            ctrl(0)    := '0';
            gpio_ctrl  <= ctrl;
            if gpio_status(0) = '0' then
                wait until gpio_status(0) = '1' for C_TIMEOUT;
            end if;
            tick(1);                                -- status se cita na ivicu takta
            assert gpio_status = X"00000001"
                report "GRESKA: obrada nije zavrsena" severity failure;
            tick(5);
            cycles := to_integer(unsigned(gpio_cycles));
        end procedure;

        -- procesor cita sve memorije i poredi ih sa ocekivanim sadrzajem
        procedure compare(phase : string; check_acc : boolean) is
        begin
            for i in 0 to G_WORDS-1 loop
                cpu_addr <= std_logic_vector(to_unsigned(i, 10));
                tick(2);
                for j in 0 to 6 loop
                    if j < AX or i >= n or check_acc then
                        checked := checked + 1;
                        if cpu_dout(j) /= expected(j)(i) then
                            errors := errors + 1;
                            if errors <= 20 then
                                report "GRESKA (" & phase & "): memorija " & integer'image(j)
                                    & ", telo " & integer'image(i) severity error;
                            end if;
                        end if;
                    end if;
                end loop;
            end loop;
        end procedure;

        file pf, ef, af : text;
        variable status : file_open_status;
        variable a, v   : integer;
    begin
        file_open(pf, "int_params.txt", read_mode);
        readline(pf, l);  read(l, n);
        readline(pf, l);  read(l, eps2);
        readline(pf, l);  read(l, k);
        assert n < G_WORDS or G_WORDS = 1024
            report "GRESKA: G_WORDS mora da bude vece od N" severity failure;
        initial(X)  := read_words("x_init.dat", 1024);
        initial(Y)  := read_words("y_init.dat", 1024);
        initial(M)  := read_words("m_init.dat", 1024);
        initial(VX) := read_words("vx_init.dat", 1024);
        initial(VY) := read_words("vy_init.dat", 1024);
        initial(AX) := (others => X"DEADBEEF");
        initial(AY) := (others => X"DEADBEEF");

        load;
        tick(3);
        resetn <= '1';
        tick(3);

        -- rezim 0: samo ubrzanja, sve ostalo mora da ostane isto
        expected := initial;
        expected(AX)(0 to n-1) := read_words("ax_expected.txt", n)(0 to n-1);
        expected(AY)(0 to n-1) := read_words("ay_expected.txt", n)(0 to n-1);
        run('0', 0, cycles_accel);
        compare("rezim 0", true);

        -- rezim 1: K koraka integracije
        file_open(ef, "int_expected.txt", read_mode);
        for i in 0 to n-1 loop
            readline(ef, l);
            read(l, a);
            assert a = i report "GRESKA: neocekivan red u int_expected.txt" severity failure;
            read(l, v);  expected(X)(i)  := std_logic_vector(to_signed(v, 32));
            read(l, v);  expected(Y)(i)  := std_logic_vector(to_signed(v, 32));
            read(l, v);  expected(VX)(i) := std_logic_vector(to_signed(v, 32));
            read(l, v);  expected(VY)(i) := std_logic_vector(to_signed(v, 32));
            read(l, v);  expected(M)(i)  := std_logic_vector(to_signed(v, 32));
        end loop;
        file_open(status, af, "int_acc_expected.txt", read_mode);
        has_acc := status = open_ok;
        if has_acc then
            for i in 0 to n-1 loop
                readline(af, l);
                read(l, a);
                read(l, v);  expected(AX)(i) := std_logic_vector(to_signed(v, 32));
                read(l, v);  expected(AY)(i) := std_logic_vector(to_signed(v, 32));
            end loop;
        else
            report "int_acc_expected.txt ne postoji: ubrzanja posle K koraka se ne proveravaju"
                severity note;
        end if;
        run('1', k, cycles_integ);
        compare("rezim 1", has_acc);

        -- ponovo rezim 0: prethodni poziv ne sme da ostavi trag
        load;
        expected := initial;
        expected(AX)(0 to n-1) := read_words("ax_expected.txt", n)(0 to n-1);
        expected(AY)(0 to n-1) := read_words("ay_expected.txt", n)(0 to n-1);
        run('0', 0, a);
        compare("ponovo rezim 0", true);
        if a /= cycles_accel then
            errors := errors + 1;
            report "GRESKA: broj taktova u rezimu 0 nije isti kao prvi put" severity error;
        end if;

        report "KRAJ: N = " & integer'image(n) & ", K = " & integer'image(k) & ", P = "
            & integer'image(G_P) & ", provera: " & integer'image(checked) & ", gresaka: "
            & integer'image(errors) & ", taktova rezim 0: " & integer'image(cycles_accel)
            & ", rezim 1: " & integer'image(cycles_integ) severity note;
        sim_done <= true;
        wait;
    end process;
end Test;
