----------------------------------------------------------------------------------
-- div: deljenje "cifru po cifru" sa vracanjem ostatka (tekst zadatka, odeljak 3).
--
--   quotient = floor( dividend / divisor ),  uz dividend < divisor * 2^G_QUOT_BW
--   za divisor = 0 izlaz su sve jedinice
--
-- Koristi se algoritam iz odeljka 3.2, sa pomeranim deliocem. Na pocetku je
-- ostatak R jednak deljeniku, a zatim za k = G_QUOT_BW-1, ..., 1, 0:
--   T = R - divisor * 2^k
--   ako je T >= 0 : bit k kolicnika je 1, R = T
--   inace         : bit k kolicnika je 0, R ostaje isto
--
-- Dve arhitekture:
--   Behavioral_div_seq       : jedan oduzimac za sve iteracije, malo resursa.
--                              Rezultat G_QUOT_BW+1 taktova posle prihvatanja ulaza;
--                              dok racuna, novi ulaz se ne prihvata.
--   Behavioral_div_pipelined : svaka iteracija je poseban stepen pajplajna.
--                              Kasnjenje tacno G_QUOT_BW, novi podaci u svakom taktu.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity div is
    generic (
        G_DIVIDEND_BW : natural := 41;  -- sirina deljenika
        G_DIVISOR_BW  : natural := 32;  -- sirina delioca
        G_QUOT_BW     : natural := 32   -- sirina kolicnika = broj iteracija
    );
    port (
        clk       : in  std_logic;
        reset     : in  std_logic;      -- sinhroni reset, aktivan na '1'
        dividend  : in  std_logic_vector(G_DIVIDEND_BW-1 downto 0);
        divisor   : in  std_logic_vector(G_DIVISOR_BW-1 downto 0);
        valid_in  : in  std_logic;
        quotient  : out std_logic_vector(G_QUOT_BW-1 downto 0);
        valid_out : out std_logic       -- tacno jedan takt za svaki podatak
    );
end div;

----------------------------------------------------------------------------------
-- Sekvencijalna realizacija
----------------------------------------------------------------------------------
architecture Behavioral_div_seq of div is
    signal busy_r  : std_logic;                                -- racunanje je u toku
    signal valid_r : std_logic;
    signal count_r : natural range 0 to G_QUOT_BW-1;
    signal rem_r   : unsigned(G_DIVIDEND_BW-1 downto 0);       -- ostatak R
    signal quot_r  : unsigned(G_QUOT_BW-1 downto 0);
    -- divisor * 2^k: pocinje od k = G_QUOT_BW-1 i u svakom koraku se pomera udesno
    signal trial_r : unsigned(G_DIVISOR_BW+G_QUOT_BW-2 downto 0);

    signal trial_fits : std_logic;                             -- nema jedinica iznad sirine R
    signal diff       : unsigned(G_DIVIDEND_BW downto 0);      -- najvisi bit je pozajmica
    signal digit      : std_logic;                             -- nova cifra kolicnika
begin

    -- Proba koja ima jedinicu iznad najviseg bita ostatka sigurno je veca od ostatka,
    -- pa je oduzimac sirok samo koliko i deljenik.
    trial_fits <= '1' when shift_right(trial_r, G_DIVIDEND_BW) = 0 else '0';
    diff       <= ('0' & rem_r) - ('0' & resize(trial_r, G_DIVIDEND_BW));
    digit      <= trial_fits and not diff(G_DIVIDEND_BW);

    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                busy_r  <= '0';
                valid_r <= '0';
                count_r <= 0;
                rem_r   <= (others => '0');
                trial_r <= (others => '0');
                quot_r  <= (others => '0');
            else
                valid_r <= '0';

                if busy_r = '0' then
                    if valid_in = '1' then              -- prihvatanje novih podataka
                        busy_r  <= '1';
                        count_r <= 0;
                        rem_r   <= unsigned(dividend);
                        trial_r <= shift_left(resize(unsigned(divisor), trial_r'length),
                                              G_QUOT_BW-1);
                        quot_r  <= (others => '0');
                    end if;
                else
                    if digit = '1' then
                        rem_r <= diff(G_DIVIDEND_BW-1 downto 0);
                    end if;
                    quot_r  <= resize(quot_r & digit, G_QUOT_BW);
                    trial_r <= shift_right(trial_r, 1);

                    if count_r = G_QUOT_BW-1 then
                        busy_r  <= '0';
                        valid_r <= '1';
                    else
                        count_r <= count_r + 1;
                    end if;
                end if;
            end if;
        end if;
    end process;

    quotient  <= std_logic_vector(quot_r);
    valid_out <= valid_r;

end Behavioral_div_seq;

----------------------------------------------------------------------------------
-- Pajplajnovana realizacija
--
-- Stepen s racuna bit k = G_QUOT_BW-1-s kolicnika. Pomeraj delioca za k mesta je u
-- svakom stepenu konstanta, pa ne trosi logiku. Donjih k bita proizvoda divisor*2^k
-- su nule, zato se porede i oduzimaju samo biti ostatka od k navise, a donjih k bita
-- ostatka samo prolazi dalje.
----------------------------------------------------------------------------------
architecture Behavioral_div_pipelined of div is

    function f_max(a, b : integer) return integer is
    begin
        if a > b then
            return a;
        else
            return b;
        end if;
    end function;

    -- Vraca r u kome su biti od k navise zamenjeni vrednoscu high.
    function replace_high(r : unsigned; high : unsigned; k : natural) return unsigned is
        variable v : unsigned(r'length-1 downto 0);
        variable h : unsigned(high'length-1 downto 0);
    begin
        v := r;
        h := high;
        for b in v'range loop
            if b >= k then
                v(b) := h(b-k);
            end if;
        end loop;
        return v;
    end function;

    -- indeks s: vrednosti na ulazu stepena s, odnosno na izlazu stepena s-1
    type t_rem     is array (0 to G_QUOT_BW) of unsigned(G_DIVIDEND_BW-1 downto 0);
    type t_divisor is array (0 to G_QUOT_BW) of unsigned(G_DIVISOR_BW-1 downto 0);
    type t_quot    is array (0 to G_QUOT_BW) of unsigned(G_QUOT_BW-1 downto 0);
    signal rem_s     : t_rem;
    signal divisor_s : t_divisor;
    signal quot_s    : t_quot;
    signal valid_s   : std_logic_vector(0 to G_QUOT_BW);
begin

    rem_s(0)     <= unsigned(dividend);
    divisor_s(0) <= unsigned(divisor);
    quot_s(0)    <= (others => '0');
    valid_s(0)   <= valid_in;

    stages : for s in 0 to G_QUOT_BW-1 generate
        constant C_K : natural := G_QUOT_BW-1-s;           -- bit kolicnika ovog stepena
        constant C_W : natural := f_max(G_DIVIDEND_BW-C_K, G_DIVISOR_BW);  -- sirina poredjenja
        signal high  : unsigned(C_W-1 downto 0);           -- biti ostatka od k navise
        signal diff  : unsigned(C_W downto 0);             -- najvisi bit je pozajmica
        signal digit : std_logic;
    begin
        high  <= resize(shift_right(rem_s(s), C_K), C_W);
        diff  <= ('0' & high) - resize(divisor_s(s), C_W+1);
        digit <= not diff(C_W);

        process(clk)
        begin
            if rising_edge(clk) then
                if reset = '1' then
                    valid_s(s+1)            <= '0';
                    rem_s(s+1)              <= (others => '0');
                    divisor_s(s+1)          <= (others => '0');
                    quot_s(s+1)(s downto 0) <= (others => '0');
                else
                    valid_s(s+1)            <= valid_s(s);
                    divisor_s(s+1)          <= divisor_s(s);
                    quot_s(s+1)(s downto 0) <= resize(quot_s(s) & digit, s+1);
                    if digit = '1' then
                        rem_s(s+1) <= replace_high(rem_s(s), diff(C_W-1 downto 0), C_K);
                    else
                        rem_s(s+1) <= rem_s(s);
                    end if;
                end if;
            end if;
        end process;

        -- jos neizracunati biti kolicnika su konstantne nule
        upper_zeros : if s < G_QUOT_BW-1 generate
            quot_s(s+1)(G_QUOT_BW-1 downto s+1) <= (others => '0');
        end generate;
    end generate;

    quotient  <= std_logic_vector(quot_s(G_QUOT_BW));
    valid_out <= valid_s(G_QUOT_BW);

end Behavioral_div_pipelined;
