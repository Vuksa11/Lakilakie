----------------------------------------------------------------------------------
-- sqrt_full_tb: siri test modula sqrt, uz dati sqrt_tb.
--
-- Rezultat se proverava po definiciji, bez fajlova: r = floor(sqrt(x) * 2^F) je jedini
-- broj za koji vazi r^2 <= x * 4^F < (r+1)^2. Proverava se i tacan takt svakog izlaza, pa
-- su pokriveni kasnjenje, neprekidan niz ulaza, pauze i reset usred racuna.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.tb_pkg.all;

entity sqrt_full_tb is
    generic (
        G_IN_BW      : natural := 30;
        G_OUT_BW     : natural := 23;
        G_OUT_FRAC   : natural := 8;
        G_PIPELINED  : boolean := true;
        G_EXHAUSTIVE : boolean := false;        -- svi ulazi, samo za male sirine
        G_RANDOM     : natural := 4000          -- broj slucajnih ulaza
    );
end sqrt_full_tb;

architecture Test of sqrt_full_tb is
    constant C_ITER : natural := (G_IN_BW + 1) / 2 + G_OUT_FRAC;

    function f_latency return natural is
    begin
        if G_PIPELINED then
            return C_ITER;
        else
            return C_ITER + 1;
        end if;
    end function;
    constant C_LAT : natural := f_latency;

    signal clk       : std_logic := '0';
    signal reset     : std_logic := '1';
    signal d_in      : std_logic_vector(G_IN_BW-1 downto 0) := (others => '0');
    signal valid_in  : std_logic := '0';
    signal d_out     : std_logic_vector(G_OUT_BW-1 downto 0);
    signal valid_out : std_logic;
    signal sim_done  : boolean := false;
    signal checking  : boolean := false;

    -- referenca: prihvaceni ulazi putuju C_LAT taktova
    type t_data is array (1 to C_LAT) of std_logic_vector(G_IN_BW-1 downto 0);
    signal ref_data  : t_data;
    signal ref_valid : std_logic_vector(1 to C_LAT) := (others => '0');
    signal ready     : std_logic;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    pipelined : if G_PIPELINED generate
        dut : entity work.sqrt(Behavioral_sqrt_pipelined)
            generic map (G_IN_BW => G_IN_BW, G_OUT_BW => G_OUT_BW, G_OUT_FRAC => G_OUT_FRAC)
            port map (clk => clk, reset => reset, d_in => d_in, valid_in => valid_in,
                      d_out => d_out, valid_out => valid_out);
        ready <= '1';
    end generate;

    sequential : if not G_PIPELINED generate
        dut : entity work.sqrt(Behavioral_sqrt_seq)
            generic map (G_IN_BW => G_IN_BW, G_OUT_BW => G_OUT_BW, G_OUT_FRAC => G_OUT_FRAC)
            port map (clk => clk, reset => reset, d_in => d_in, valid_in => valid_in,
                      d_out => d_out, valid_out => valid_out);
        -- sekvencijalni modul prihvata nov podatak tek kada zavrsi prethodni
        ready <= '1' when unsigned(ref_valid(1 to C_LAT-1)) = 0 else '0';
    end generate;

    reference : process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                ref_valid <= (others => '0');
            else
                ref_valid <= (valid_in and ready) & ref_valid(1 to C_LAT-1);
                ref_data  <= d_in & ref_data(1 to C_LAT-1);
            end if;
        end if;
    end process;

    stimulus : process
        variable seed : t_seed := (11, 22);
        variable v    : std_logic_vector(G_IN_BW-1 downto 0);
        variable n    : natural;
        variable root, sq : unsigned(G_IN_BW+1 downto 0);

        -- salje jedan ulaz i ceka da bude prihvacen, a zatim pravi pauzu
        procedure send(value : std_logic_vector; gap : natural) is
        begin
            d_in     <= value;
            valid_in <= '1';
            loop
                wait until rising_edge(clk);
                exit when ready = '1';
            end loop;
            valid_in <= '0';
            for i in 1 to gap loop
                wait until rising_edge(clk);
            end loop;
        end procedure;
    begin
        for i in 1 to 3 loop
            wait until rising_edge(clk);
        end loop;
        reset    <= '0';
        checking <= true;

        -- krajnje vrednosti, pa tacni kvadrati i njihovi susedi
        v := (others => '0');  send(v, 0);
        v := (others => '1');  send(v, 0);
        for k in 0 to (G_IN_BW + 1) / 2 - 1 loop
            for d in 0 to 2 loop
                root := shift_left(to_unsigned(1, G_IN_BW+2), k) + d;
                sq   := resize(root * root, G_IN_BW+2);
                if sq < shift_left(to_unsigned(1, G_IN_BW+2), G_IN_BW) - 1 then
                    v := std_logic_vector(resize(sq, G_IN_BW));      send(v, 0);
                    v := std_logic_vector(resize(sq - 1, G_IN_BW));  send(v, 0);
                    v := std_logic_vector(resize(sq + 1, G_IN_BW));  send(v, 0);
                end if;
            end loop;
        end loop;

        if G_EXHAUSTIVE then
            for i in natural range 0 to 2**G_IN_BW - 1 loop
                send(std_logic_vector(to_unsigned(i, G_IN_BW)), 0);
            end loop;
        end if;

        -- slucajne vrednosti svih velicina: prvo bez pauza, zatim sa pauzama
        for i in 1 to G_RANDOM loop
            random_vector(seed, v);
            random_natural(seed, 0, G_IN_BW-1, n);
            v := std_logic_vector(shift_right(unsigned(v), n));
            if i <= G_RANDOM/2 then
                n := 0;
            else
                random_natural(seed, 0, 4, n);
            end if;
            send(v, n);
        end loop;

        -- valid_in traje dugo, a ulaz se menja u svakom taktu
        for i in 1 to 10*C_LAT loop
            random_vector(seed, v);
            d_in     <= v;
            valid_in <= '1';
            wait until rising_edge(clk);
        end loop;

        -- reset usred racuna, uz ulaze koji i dalje pristizu
        reset <= '1';
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        assert valid_out = '0' and unsigned(d_out) = 0
            report "GRESKA: reset nije obrisao izlaz" severity failure;
        reset <= '0';
        for i in 1 to 3*C_LAT loop
            random_vector(seed, v);
            d_in <= v;
            wait until rising_edge(clk);
        end loop;
        valid_in <= '0';
        for i in 1 to C_LAT+3 loop
            wait until rising_edge(clk);
        end loop;
        sim_done <= true;
        wait;
    end process;

    checker : process
        constant C_W : natural := G_IN_BW + 2*G_OUT_FRAC + 2*G_OUT_BW + 4;
        variable x, r       : unsigned(C_W-1 downto 0);
        variable low, high  : unsigned(2*C_W-1 downto 0);
        variable checks, errors : natural := 0;
    begin
        wait until rising_edge(clk) or sim_done;
        if sim_done then
            finish("sqrt_full_tb " & integer'image(G_IN_BW) & "/" & integer'image(G_OUT_BW) & "/"
                   & integer'image(G_OUT_FRAC) & " pipelined=" & boolean'image(G_PIPELINED),
                   checks, errors);
            wait;
        end if;
        if checking then
            if valid_out /= ref_valid(C_LAT) then
                errors := errors + 1;
                report "GRESKA: valid_out u pogresnom taktu" severity error;
            elsif valid_out = '1' then
                checks := checks + 1;
                x    := shift_left(resize(unsigned(ref_data(C_LAT)), C_W), 2*G_OUT_FRAC);
                r    := resize(unsigned(d_out), C_W);
                low  := r * r;
                high := (r + 1) * (r + 1);
                if not (low <= x and x < high) then
                    errors := errors + 1;
                    report "GRESKA: sqrt(" & image(ref_data(C_LAT)) & ") = " & image(d_out)
                        severity error;
                end if;
            end if;
        end if;
    end process;
end Test;
