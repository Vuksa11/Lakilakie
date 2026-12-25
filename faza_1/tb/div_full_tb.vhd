----------------------------------------------------------------------------------
-- div_full_tb: siri test modula div, uz dati div_tb.
--
-- Rezultat se proverava po definiciji: q = floor(n/d) je jedini broj za koji vazi
-- q*d <= n < (q+1)*d. Za d = 0, i kada kolicnik ne staje u G_QUOT_BW bita, ocekuju se sve
-- jedinice. Proverava se i tacan takt svakog izlaza.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.tb_pkg.all;

entity div_full_tb is
    generic (
        G_DIVIDEND_BW : natural := 41;
        G_DIVISOR_BW  : natural := 32;
        G_QUOT_BW     : natural := 32;
        G_PIPELINED   : boolean := true;
        G_EXHAUSTIVE  : boolean := false;       -- svi parovi, samo za male sirine
        G_RANDOM      : natural := 4000
    );
end div_full_tb;

architecture Test of div_full_tb is
    function f_latency return natural is
    begin
        if G_PIPELINED then
            return G_QUOT_BW;
        else
            return G_QUOT_BW + 1;
        end if;
    end function;
    constant C_LAT : natural := f_latency;

    signal clk       : std_logic := '0';
    signal reset     : std_logic := '1';
    signal dividend  : std_logic_vector(G_DIVIDEND_BW-1 downto 0) := (others => '0');
    signal divisor   : std_logic_vector(G_DIVISOR_BW-1 downto 0) := (others => '0');
    signal valid_in  : std_logic := '0';
    signal quotient  : std_logic_vector(G_QUOT_BW-1 downto 0);
    signal valid_out : std_logic;
    signal sim_done  : boolean := false;
    signal checking  : boolean := false;

    type t_n is array (1 to C_LAT) of std_logic_vector(G_DIVIDEND_BW-1 downto 0);
    type t_d is array (1 to C_LAT) of std_logic_vector(G_DIVISOR_BW-1 downto 0);
    signal ref_n     : t_n;
    signal ref_d     : t_d;
    signal ref_valid : std_logic_vector(1 to C_LAT) := (others => '0');
    signal ready     : std_logic;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    pipelined : if G_PIPELINED generate
        dut : entity work.div(Behavioral_div_pipelined)
            generic map (G_DIVIDEND_BW => G_DIVIDEND_BW, G_DIVISOR_BW => G_DIVISOR_BW,
                         G_QUOT_BW => G_QUOT_BW)
            port map (clk => clk, reset => reset, dividend => dividend, divisor => divisor,
                      valid_in => valid_in, quotient => quotient, valid_out => valid_out);
        ready <= '1';
    end generate;

    sequential : if not G_PIPELINED generate
        dut : entity work.div(Behavioral_div_seq)
            generic map (G_DIVIDEND_BW => G_DIVIDEND_BW, G_DIVISOR_BW => G_DIVISOR_BW,
                         G_QUOT_BW => G_QUOT_BW)
            port map (clk => clk, reset => reset, dividend => dividend, divisor => divisor,
                      valid_in => valid_in, quotient => quotient, valid_out => valid_out);
        ready <= '1' when unsigned(ref_valid(1 to C_LAT-1)) = 0 else '0';
    end generate;

    reference : process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                ref_valid <= (others => '0');
            else
                ref_valid <= (valid_in and ready) & ref_valid(1 to C_LAT-1);
                ref_n     <= dividend & ref_n(1 to C_LAT-1);
                ref_d     <= divisor & ref_d(1 to C_LAT-1);
            end if;
        end if;
    end process;

    stimulus : process
        variable seed   : t_seed := (33, 44);
        variable n      : std_logic_vector(G_DIVIDEND_BW-1 downto 0);
        variable d      : std_logic_vector(G_DIVISOR_BW-1 downto 0);
        variable s, gap : natural;

        procedure send(vn, vd : std_logic_vector; pause : natural) is
        begin
            dividend <= vn;
            divisor  <= vd;
            valid_in <= '1';
            loop
                wait until rising_edge(clk);
                exit when ready = '1';
            end loop;
            valid_in <= '0';
            for i in 1 to pause loop
                wait until rising_edge(clk);
            end loop;
        end procedure;
    begin
        for i in 1 to 3 loop
            wait until rising_edge(clk);
        end loop;
        reset    <= '0';
        checking <= true;

        if G_EXHAUSTIVE then
            for i in natural range 0 to 2**G_DIVIDEND_BW - 1 loop
                for k in natural range 0 to 2**G_DIVISOR_BW - 1 loop
                    send(std_logic_vector(to_unsigned(i, G_DIVIDEND_BW)),
                         std_logic_vector(to_unsigned(k, G_DIVISOR_BW)), 0);
                end loop;
            end loop;
        end if;

        -- deljenik 2^(G_DIVIDEND_BW-1), kao u akceleratoru, i mali delioci oko granice zasicenja
        n := (others => '0');
        n(n'high) := '1';
        for k in 0 to 300 loop
            send(n, std_logic_vector(resize(to_unsigned(k, 9), G_DIVISOR_BW)), 0);
        end loop;
        d := (others => '1');  send(n, d, 0);
        n := (others => '1');  send(n, d, 0);
        n := (others => '0');  send(n, d, 0);
        d := (others => '0');  send(n, d, 0);

        for i in 1 to G_RANDOM loop
            random_vector(seed, n);
            random_vector(seed, d);
            random_natural(seed, 0, G_DIVISOR_BW-1, s);
            d := std_logic_vector(shift_right(unsigned(d), s));
            random_natural(seed, 0, G_DIVIDEND_BW-1, s);
            if i mod 2 = 0 then
                n := std_logic_vector(shift_right(unsigned(n), s));
            end if;
            if i <= G_RANDOM/2 then
                gap := 0;
            else
                random_natural(seed, 0, 4, gap);
            end if;
            send(n, d, gap);
        end loop;

        -- valid_in traje dugo, pa reset usred racuna
        for i in 1 to 12*C_LAT loop
            random_vector(seed, n);
            random_vector(seed, d);
            dividend <= n;
            divisor  <= d;
            valid_in <= '1';
            if i = 9*C_LAT then
                reset <= '1';
            elsif i = 9*C_LAT + 2 then
                assert valid_out = '0' and unsigned(quotient) = 0
                    report "GRESKA: reset nije obrisao izlaz" severity failure;
                reset <= '0';
            end if;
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
        constant C_W : natural := G_DIVIDEND_BW + G_DIVISOR_BW + G_QUOT_BW + 2;
        variable n, d, q, all_ones, limit : unsigned(C_W-1 downto 0);
        variable low, high : unsigned(2*C_W-1 downto 0);
        variable checks, errors : natural := 0;
        variable ok : boolean;
    begin
        wait until rising_edge(clk) or sim_done;
        if sim_done then
            finish("div_full_tb " & integer'image(G_DIVIDEND_BW) & "/" & integer'image(G_DIVISOR_BW)
                   & "/" & integer'image(G_QUOT_BW) & " pipelined=" & boolean'image(G_PIPELINED),
                   checks, errors);
            wait;
        end if;
        if checking then
            if valid_out /= ref_valid(C_LAT) then
                errors := errors + 1;
                report "GRESKA: valid_out u pogresnom taktu" severity error;
            elsif valid_out = '1' then
                checks   := checks + 1;
                n        := resize(unsigned(ref_n(C_LAT)), C_W);
                d        := resize(unsigned(ref_d(C_LAT)), C_W);
                q        := resize(unsigned(quotient), C_W);
                limit    := shift_left(d, G_QUOT_BW);       -- n < limit: kolicnik staje
                all_ones := shift_left(to_unsigned(1, C_W), G_QUOT_BW) - 1;
                if n < limit then
                    low  := q * d;
                    high := (q + 1) * d;
                    ok   := low <= n and n < high;
                else
                    ok   := q = all_ones;
                end if;
                if not ok then
                    errors := errors + 1;
                    report "GRESKA: " & image(ref_n(C_LAT)) & " / " & image(ref_d(C_LAT)) & " = "
                        & image(quotient) severity error;
                end if;
            end if;
        end if;
    end process;
end Test;
