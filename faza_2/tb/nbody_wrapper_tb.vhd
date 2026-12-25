----------------------------------------------------------------------------------
-- nbody_wrapper_tb: osnovni sistem sa DATIM omotacem nbody_bd_wrapper.
--
-- Sistem se pokrece onako kako to radi procesor preko GPIO registara, a blok memorije su
-- modeli bram_model sa kasnjenjem od jednog takta. Fajlovi su isti kao za nbody_tb.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use STD.TEXTIO.ALL;
use work.tb_pkg.all;

entity nbody_wrapper_tb is
end nbody_wrapper_tb;

architecture Test of nbody_wrapper_tb is
    subtype t_word is std_logic_vector(31 downto 0);
    type t_words is array (0 to 4) of t_word;           -- x y m ax ay
    type t_we is array (0 to 4) of std_logic_vector(3 downto 0);
    signal clk      : std_logic := '0';
    signal resetn   : std_logic := '0';
    signal gpio_ctrl, gpio_n, gpio_eps2 : t_word := (others => '0');
    signal gpio_status, gpio_cycles : t_word;
    signal b_clk, b_rst, b_en : std_logic_vector(0 to 4);
    signal b_we     : t_we;
    signal b_addr, b_din, b_dout : t_words;
    -- port A: strana procesora
    signal cpu_we   : std_logic_vector(0 to 4) := (others => '0');
    signal cpu_addr : std_logic_vector(9 downto 0) := (others => '0');
    signal cpu_din  : t_words := (others => (others => '0'));
    signal cpu_dout : t_words;
    signal sim_done : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.nbody_bd_wrapper
        port map (
            clk => clk, resetn => resetn, gpio_ctrl => gpio_ctrl, gpio_n => gpio_n,
            gpio_eps2 => gpio_eps2, gpio_status => gpio_status, gpio_cycles => gpio_cycles,
            bram_x_clk => b_clk(0), bram_x_rst => b_rst(0), bram_x_en => b_en(0), bram_x_we => b_we(0),
            bram_x_addr => b_addr(0), bram_x_din => b_din(0), bram_x_dout => b_dout(0),
            bram_y_clk => b_clk(1), bram_y_rst => b_rst(1), bram_y_en => b_en(1), bram_y_we => b_we(1),
            bram_y_addr => b_addr(1), bram_y_din => b_din(1), bram_y_dout => b_dout(1),
            bram_m_clk => b_clk(2), bram_m_rst => b_rst(2), bram_m_en => b_en(2), bram_m_we => b_we(2),
            bram_m_addr => b_addr(2), bram_m_din => b_din(2), bram_m_dout => b_dout(2),
            bram_ax_clk => b_clk(3), bram_ax_rst => b_rst(3), bram_ax_en => b_en(3), bram_ax_we => b_we(3),
            bram_ax_addr => b_addr(3), bram_ax_din => b_din(3), bram_ax_dout => b_dout(3),
            bram_ay_clk => b_clk(4), bram_ay_rst => b_rst(4), bram_ay_en => b_en(4), bram_ay_we => b_we(4),
            bram_ay_addr => b_addr(4), bram_ay_din => b_din(4), bram_ay_dout => b_dout(4));

    memories : for i in 0 to 4 generate
        mem : entity work.bram_model
            port map (clk => clk, a_we => cpu_we(i), a_addr => cpu_addr, a_din => cpu_din(i),
                      a_dout => cpu_dout(i), b_en => b_en(i), b_we => b_we(i), b_addr => b_addr(i),
                      b_din => b_din(i), b_dout => b_dout(i));
    end generate;

    process
        file fx, fy, fm, fp, fa, fb : text;
        variable l : line;
        variable n, e : integer;
        variable v : t_word;
        variable checks, errors : natural := 0;
    begin
        file_open(fp, "nbody_params.txt", read_mode);
        readline(fp, l);  read(l, n);
        readline(fp, l);  read(l, e);
        file_open(fx, "x_init.dat", read_mode);
        file_open(fy, "y_init.dat", read_mode);
        file_open(fm, "m_init.dat", read_mode);
        for i in 0 to 1023 loop
            readline(fx, l);  read_vector(l, v);  cpu_din(0) <= v;
            readline(fy, l);  read_vector(l, v);  cpu_din(1) <= v;
            readline(fm, l);  read_vector(l, v);  cpu_din(2) <= v;
            cpu_din(3) <= X"DEADBEEF";
            cpu_din(4) <= X"DEADBEEF";
            cpu_addr <= std_logic_vector(to_unsigned(i, 10));
            cpu_we   <= (others => '1');
            wait until rising_edge(clk);
        end loop;
        cpu_we <= (others => '0');
        resetn <= '1';
        gpio_n    <= std_logic_vector(to_unsigned(n, 32));
        gpio_eps2 <= std_logic_vector(to_unsigned(e, 32));
        for run in 1 to 2 loop                          -- dva poziva zaredom
            for i in 1 to 5 loop
                wait until rising_edge(clk);
            end loop;
            gpio_ctrl(0) <= '1';
            for i in 1 to 10 loop
                wait until rising_edge(clk);
            end loop;
            gpio_ctrl(0) <= '0';
            wait until rising_edge(clk) and gpio_status(0) = '1' for 100 us;
            if gpio_status /= X"00000001" then
                errors := errors + 1;
                report "GRESKA: obrada nije zavrsena" severity error;
            end if;
        end loop;
        file_open(fa, "ax_expected.txt", read_mode);
        file_open(fb, "ay_expected.txt", read_mode);
        for i in 0 to 1023 loop
            cpu_addr <= std_logic_vector(to_unsigned(i, 10));
            wait until rising_edge(clk);
            wait until rising_edge(clk);
            wait for 1 ns;
            checks := checks + 1;
            v := X"DEADBEEF";
            if i < n then
                readline(fa, l);  read_vector(l, v);
            end if;
            if cpu_dout(3) /= v then
                errors := errors + 1;
                report "GRESKA: ax(" & integer'image(i) & ")" severity error;
            end if;
            if i < n then
                readline(fb, l);  read_vector(l, v);
            end if;
            if cpu_dout(4) /= v then
                errors := errors + 1;
                report "GRESKA: ay(" & integer'image(i) & ")" severity error;
            end if;
        end loop;
        finish("nbody_wrapper_tb N=" & integer'image(n) & " taktova="
               & integer'image(to_integer(unsigned(gpio_cycles))), checks, errors);
        sim_done <= true;
        wait;
    end process;
end Test;
