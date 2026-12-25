----------------------------------------------------------------------------------
-- nbody_integrator_tb: po jedan prolaz nad svim telima, prema Pajton modelu
-- (integrator_cases.txt), za N od 1 do 64 i sve tri vrste prolaza.
--
-- Test sadrzi sedam memorija sa jednim portom. Proverava se:
--   * sadrzaj svih memorija posle prolaza, i iza N-tog tela,
--   * tacno jedan upis po telu, i to samo u memorije koje taj prolaz sme da menja,
--   * da se port nikad istovremeno ne koristi za citanje i upis,
--   * da se ne cita nijedno telo van opsega 0 .. N-1,
--   * trajanje prolaza: za svaki blok od b tela 1 + b + C_MEM_LATENCY +
--     max(b, C_LAT_KICK_DRIFT + 2) taktova, i jedan takt na kraju.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use STD.TEXTIO.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;
use work.nbody_integ_pkg.all;
use work.tb_pkg.all;

entity nbody_integrator_tb is
    generic (G_BLOCK_SIZE : positive := 16);
end nbody_integrator_tb;

architecture Test of nbody_integrator_tb is
    constant C_A : natural := 7;
    signal clk       : std_logic := '0';
    signal reset     : std_logic := '1';
    signal start     : std_logic := '0';
    signal pass_mode : std_logic_vector(1 downto 0) := "00";
    signal n_bodies  : std_logic_vector(C_A downto 0) := (others => '0');
    signal busy, done, rd_en : std_logic;
    signal rd_addr, wr_addr  : std_logic_vector(C_A-1 downto 0);
    signal x_in, y_in, x_out, y_out     : std_logic_vector(C_POS_BW-1 downto 0) := (others => '0');
    signal vx_in, vy_in, vx_out, vy_out : std_logic_vector(C_V_BW-1 downto 0) := (others => '0');
    signal ax_in, ay_in : std_logic_vector(C_A_BW-1 downto 0) := (others => '0');
    signal wr_pos_en, wr_vel_en, wr_mass_zero_en : std_logic;
    signal sim_done  : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.nbody_integrator
        generic map (G_ADDR_BW => C_A, G_BLOCK_SIZE => G_BLOCK_SIZE)
        port map (clk => clk, reset => reset, start => start, pass_mode => pass_mode,
                  n_bodies => n_bodies, busy => busy, done => done, rd_en => rd_en,
                  rd_addr => rd_addr, x_in => x_in, y_in => y_in, vx_in => vx_in, vy_in => vy_in,
                  ax_in => ax_in, ay_in => ay_in, wr_addr => wr_addr, x_out => x_out,
                  y_out => y_out, vx_out => vx_out, vy_out => vy_out, wr_pos_en => wr_pos_en,
                  wr_vel_en => wr_vel_en, wr_mass_zero_en => wr_mass_zero_en);

    process
        -- jedna rec stanja: x y m vx vy ax ay
        subtype t_word is std_logic_vector(2*C_POS_BW+C_M_BW+2*C_V_BW+2*C_A_BW-1 downto 0);
        type t_state is array (natural range 0 to 2**C_A-1) of t_word;
        type t_count is array (natural range 0 to 2**C_A-1) of natural;
        variable mem, expected : t_state;
        variable stage1  : t_word := (others => '0');
        variable count   : t_count;
        file f           : text open read_mode is "integrator_cases.txt";
        variable l       : line;
        variable n, mode, a, b, left, cycles, exp_cycles : natural;
        variable checks, errors : natural := 0;
        variable seed    : t_seed := (35, 36);
        variable any_write : std_logic;
        variable ax, ay  : std_logic_vector(C_A_BW-1 downto 0);

        constant C_AY : natural := 0;
        constant C_AX : natural := C_AY + C_A_BW;
        constant C_VY : natural := C_AX + C_A_BW;
        constant C_VX : natural := C_VY + C_V_BW;
        constant C_M  : natural := C_VX + C_V_BW;
        constant C_Y  : natural := C_M + C_M_BW;
        constant C_X  : natural := C_Y + C_POS_BW;

        procedure fail(message : string) is
        begin
            errors := errors + 1;
            report "GRESKA (N = " & integer'image(n) & ", prolaz " & integer'image(mode) & "): "
                & message severity error;
        end procedure;

        -- jedan takt: ivica, pa ponasanje memorija prema signalima koji su vazili pre nje
        procedure tick is
            variable v_rd_en, v_pos, v_vel, v_zero : std_logic;
            variable v_ra, v_wa : natural;
            variable vx, vy : std_logic_vector(C_V_BW-1 downto 0);
            variable px, py : std_logic_vector(C_POS_BW-1 downto 0);
        begin
            v_rd_en := rd_en;  v_pos := wr_pos_en;  v_vel := wr_vel_en;  v_zero := wr_mass_zero_en;
            px := x_out;  py := y_out;  vx := vx_out;  vy := vy_out;
            any_write := v_pos or v_vel or v_zero;
            if v_rd_en = '1' then
                v_ra := to_integer(unsigned(rd_addr));
            end if;
            if any_write = '1' then
                v_wa := to_integer(unsigned(wr_addr));
            end if;
            wait until rising_edge(clk);
            if v_rd_en = '1' and any_write = '1' then
                fail("istovremeno citanje i upis");
            end if;
            if v_rd_en = '1' then
                if v_ra >= n then
                    fail("citanje adrese " & integer'image(v_ra));
                end if;
                x_in  <= stage1(C_X+C_POS_BW-1 downto C_X);
                y_in  <= stage1(C_Y+C_POS_BW-1 downto C_Y);
                vx_in <= stage1(C_VX+C_V_BW-1 downto C_VX);
                vy_in <= stage1(C_VY+C_V_BW-1 downto C_VY);
                ax_in <= stage1(C_AX+C_A_BW-1 downto C_AX);
                ay_in <= stage1(C_AY+C_A_BW-1 downto C_AY);
                stage1 := mem(v_ra);
            end if;
            if any_write = '1' then
                count(v_wa) := count(v_wa) + 1;
                random_vector(seed, stage1);        -- posle upisa izlaz memorije je smece
                if v_pos = '1' then
                    mem(v_wa)(C_X+C_POS_BW-1 downto C_X) := px;
                    mem(v_wa)(C_Y+C_POS_BW-1 downto C_Y) := py;
                end if;
                if v_vel = '1' then
                    mem(v_wa)(C_VX+C_V_BW-1 downto C_VX) := vx;
                    mem(v_wa)(C_VY+C_V_BW-1 downto C_VY) := vy;
                end if;
                if v_zero = '1' then
                    mem(v_wa)(C_M+C_M_BW-1 downto C_M) := (others => '0');
                end if;
                if (v_pos = '1') /= (mode >= 2) or (v_vel = '1') /= (mode mod 2 = 1)
                   or (v_zero = '1' and mode = 1) then
                    fail("upis u memoriju koju ovaj prolaz ne menja");
                end if;
            end if;
            wait for 1 ns;
        end procedure;
    begin
        n := 1;
        mode := 1;
        for i in 1 to 3 loop
            wait until rising_edge(clk);
        end loop;
        wait for 1 ns;
        reset <= '0';
        while not endfile(f) loop
            readline(f, l);
            read(l, n);
            read(l, mode);
            for i in mem'range loop                 -- iza N-tog tela su slucajni podaci
                random_vector(seed, mem(i));
            end loop;
            expected := mem;
            for i in 0 to n-1 loop
                readline(f, l);
                read_vector(l, mem(i)(C_X+C_POS_BW-1 downto C_X));
                read_vector(l, mem(i)(C_Y+C_POS_BW-1 downto C_Y));
                read_vector(l, mem(i)(C_M+C_M_BW-1 downto C_M));
                read_vector(l, mem(i)(C_VX+C_V_BW-1 downto C_VX));
                read_vector(l, mem(i)(C_VY+C_V_BW-1 downto C_VY));
                read_vector(l, ax);
                read_vector(l, ay);
                mem(i)(C_AX+C_A_BW-1 downto C_AX) := ax;
                mem(i)(C_AY+C_A_BW-1 downto C_AY) := ay;
                expected(i) := mem(i);              -- ubrzanja se ne menjaju
                read_vector(l, expected(i)(C_X+C_POS_BW-1 downto C_X));
                read_vector(l, expected(i)(C_Y+C_POS_BW-1 downto C_Y));
                read_vector(l, expected(i)(C_M+C_M_BW-1 downto C_M));
                read_vector(l, expected(i)(C_VX+C_V_BW-1 downto C_VX));
                read_vector(l, expected(i)(C_VY+C_V_BW-1 downto C_VY));
            end loop;
            count := (others => 0);

            pass_mode <= std_logic_vector(to_unsigned(mode, 2));
            n_bodies  <= std_logic_vector(to_unsigned(n, C_A+1));
            start     <= '1';
            tick;
            start     <= '0';
            pass_mode <= not std_logic_vector(to_unsigned(mode, 2));    -- zakljucano na startu
            n_bodies  <= (others => '1');
            if busy /= '1' or done /= '0' then
                fail("start nije prihvacen");
            end if;
            cycles := 0;
            while done = '0' and cycles < 5000 loop
                cycles := cycles + 1;
                if cycles = 9 then                  -- start tokom rada se ne uzima u obzir
                    start <= '1';
                else
                    start <= '0';
                end if;
                tick;
            end loop;
            start <= '0';

            exp_cycles := 1;
            left := n;
            while left > 0 loop
                b := G_BLOCK_SIZE;
                if left < b then
                    b := left;
                end if;
                left := left - b;
                a := C_LAT_KICK_DRIFT + 2;
                if b > a then
                    a := b;
                end if;
                exp_cycles := exp_cycles + 1 + b + C_MEM_LATENCY + a;
            end loop;
            checks := checks + 1;
            if cycles /= exp_cycles then
                fail("trajanje " & integer'image(cycles) & ", ocekivano " & integer'image(exp_cycles));
            end if;
            for i in 1 to 12 loop                   -- posle done nema zakasnelih upisa
                tick;
                if done /= '1' or busy /= '0' or any_write /= '0' then
                    fail("aktivnost posle zavrsetka");
                end if;
            end loop;
            for i in mem'range loop
                checks := checks + 1;
                if mem(i) /= expected(i) then
                    fail("pogresno stanje tela " & integer'image(i));
                end if;
                if (i < n and count(i) /= 1) or (i >= n and count(i) /= 0) then
                    fail("telo " & integer'image(i) & " upisano " & integer'image(count(i)) & " puta");
                end if;
            end loop;
        end loop;
        finish("nbody_integrator_tb blok=" & integer'image(G_BLOCK_SIZE), checks, errors);
        sim_done <= true;
        wait;
    end process;
end Test;
