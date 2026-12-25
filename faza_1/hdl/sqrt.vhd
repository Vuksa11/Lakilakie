----------------------------------------------------------------------------------
-- sqrt: kvadratni koren metodom "cifru po cifru" (tekst zadatka, odeljak 2).
--
--   d_out = floor( sqrt(d_in) * 2^G_OUT_FRAC )
--
-- Broj iteracija: C_ITER = ceil(G_IN_BW / 2) + G_OUT_FRAC. Svaka iteracija daje
-- jednu cifru (bit) korena, od najvise ka najnizoj:
--   ostatak' = ostatak & sledeci par bita ulaza
--   proba    = 4*P + 1, odnosno P & "01"            (P je do sada izracunati koren)
--   ako je ostatak' >= proba : cifra 1, ostatak = ostatak' - proba
--   inace                    : cifra 0, ostatak = ostatak'
-- Posle poslednjeg para ulaza dopisuju se parovi "00", po jedan za svaki
-- razlomljeni bit.
--
-- Dve arhitekture:
--   Behavioral_sqrt_seq       : jedan oduzimac za sve iteracije, malo resursa.
--                               Rezultat C_ITER+1 taktova posle prihvatanja ulaza;
--                               dok racuna, novi ulaz se ne prihvata.
--   Behavioral_sqrt_pipelined : svaka iteracija je poseban stepen pajplajna.
--                               Kasnjenje tacno C_ITER, novi podatak u svakom taktu.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity sqrt is
    generic (
        G_IN_BW    : natural := 16;     -- sirina ulaza
        G_OUT_BW   : natural := 16;     -- sirina izlaza
        G_OUT_FRAC : natural := 8       -- broj razlomljenih bita izlaza
    );
    port (
        clk       : in  std_logic;
        reset     : in  std_logic;      -- sinhroni reset, aktivan na '1'
        d_in      : in  std_logic_vector(G_IN_BW-1 downto 0);
        valid_in  : in  std_logic;
        d_out     : out std_logic_vector(G_OUT_BW-1 downto 0);
        valid_out : out std_logic       -- tacno jedan takt za svaki podatak
    );
end sqrt;

----------------------------------------------------------------------------------
-- Sekvencijalna realizacija
----------------------------------------------------------------------------------
architecture Behavioral_sqrt_seq of sqrt is
    constant C_PAIRS : natural := (G_IN_BW + 1) / 2;       -- parovi bita ulaza
    constant C_ITER  : natural := C_PAIRS + G_OUT_FRAC;    -- broj iteracija

    signal busy_r  : std_logic;                            -- racunanje je u toku
    signal valid_r : std_logic;
    signal count_r : natural range 0 to C_ITER-1;
    signal rad_r   : unsigned(2*C_PAIRS-1 downto 0);       -- jos neiskorisceni biti ulaza
    signal root_r  : unsigned(C_ITER-1 downto 0);          -- do sada izracunate cifre
    -- Ostatak pre poslednje iteracije staje u C_ITER bita, a posle nje nije potreban.
    signal rem_r   : unsigned(C_ITER-1 downto 0);

    signal rem_tmp : unsigned(C_ITER+1 downto 0);          -- ostatak sa dopisanim parom
    signal trial   : unsigned(C_ITER+1 downto 0);          -- 4P + 1
    signal diff    : unsigned(C_ITER+2 downto 0);          -- najvisi bit je pozajmica
    signal digit   : std_logic;                            -- nova cifra korena
begin

    -- jedna iteracija: jedan oduzimac daje i odluku i novi ostatak
    rem_tmp <= rem_r & rad_r(2*C_PAIRS-1 downto 2*C_PAIRS-2);
    trial   <= resize(root_r & "01", C_ITER+2);
    diff    <= ('0' & rem_tmp) - ('0' & trial);
    digit   <= not diff(C_ITER+2);

    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                busy_r  <= '0';
                valid_r <= '0';
                count_r <= 0;
                rad_r   <= (others => '0');
                root_r  <= (others => '0');
                rem_r   <= (others => '0');
            else
                valid_r <= '0';

                if busy_r = '0' then
                    if valid_in = '1' then              -- prihvatanje novog podatka
                        busy_r  <= '1';
                        count_r <= 0;
                        rad_r   <= resize(unsigned(d_in), 2*C_PAIRS);
                        root_r  <= (others => '0');
                        rem_r   <= (others => '0');
                    end if;
                else
                    rad_r  <= shift_left(rad_r, 2);     -- na kraj ulaze nule: parovi "00"
                    root_r <= resize(root_r & digit, C_ITER);
                    if digit = '1' then
                        rem_r <= resize(diff, C_ITER);
                    else
                        rem_r <= resize(rem_tmp, C_ITER);
                    end if;

                    if count_r = C_ITER-1 then
                        busy_r  <= '0';
                        valid_r <= '1';
                    else
                        count_r <= count_r + 1;
                    end if;
                end if;
            end if;
        end if;
    end process;

    d_out     <= std_logic_vector(resize(root_r, G_OUT_BW));
    valid_out <= valid_r;

end Behavioral_sqrt_seq;

----------------------------------------------------------------------------------
-- Pajplajnovana realizacija
--
-- Stepen k prima k vec izracunatih cifara i racuna sledecu. Sirine registara rastu
-- od stepena do stepena: posle k cifara koren ima k bita, a ostatak je najvise 2P,
-- pa staje u k+1 bit. Biti koji su sigurno nula ne cuvaju se u registrima.
----------------------------------------------------------------------------------
architecture Behavioral_sqrt_pipelined of sqrt is
    constant C_PAIRS : natural := (G_IN_BW + 1) / 2;
    constant C_ITER  : natural := C_PAIRS + G_OUT_FRAC;

    -- indeks k: vrednosti na ulazu stepena k, odnosno na izlazu stepena k-1
    type t_rad  is array (0 to C_ITER) of unsigned(2*C_PAIRS-1 downto 0);
    type t_root is array (0 to C_ITER) of unsigned(C_ITER-1 downto 0);
    type t_rem  is array (0 to C_ITER) of unsigned(C_ITER downto 0);
    signal rad_s   : t_rad;
    signal root_s  : t_root;
    signal rem_s   : t_rem;
    signal valid_s : std_logic_vector(0 to C_ITER);
begin

    rad_s(0)   <= resize(unsigned(d_in), 2*C_PAIRS);
    root_s(0)  <= (others => '0');
    rem_s(0)   <= (others => '0');
    valid_s(0) <= valid_in;

    stages : for k in 0 to C_ITER-1 generate
        signal rem_tmp : unsigned(k+2 downto 0);           -- ostatak sa dopisanim parom
        signal trial   : unsigned(k+2 downto 0);           -- 4P + 1
        signal diff    : unsigned(k+3 downto 0);           -- najvisi bit je pozajmica
        signal digit   : std_logic;                        -- cifra koju racuna stepen k
    begin
        rem_tmp <= resize(rem_s(k) & rad_s(k)(2*C_PAIRS-1 downto 2*C_PAIRS-2), k+3);
        trial   <= resize(root_s(k) & "01", k+3);
        diff    <= ('0' & rem_tmp) - ('0' & trial);
        digit   <= not diff(k+3);

        process(clk)
        begin
            if rising_edge(clk) then
                if reset = '1' then
                    valid_s(k+1)              <= '0';
                    root_s(k+1)(k downto 0)   <= (others => '0');
                    rem_s(k+1)(k+1 downto 0)  <= (others => '0');
                else
                    valid_s(k+1)              <= valid_s(k);
                    root_s(k+1)(k downto 0)   <= resize(root_s(k) & digit, k+1);
                    if digit = '1' then
                        rem_s(k+1)(k+1 downto 0) <= diff(k+1 downto 0);
                    else
                        rem_s(k+1)(k+1 downto 0) <= rem_tmp(k+1 downto 0);
                    end if;
                end if;
            end if;
        end process;

        -- biti iznad potrebne sirine su konstantne nule
        upper_zeros : if k < C_ITER-1 generate
            root_s(k+1)(C_ITER-1 downto k+1) <= (others => '0');
            rem_s(k+1)(C_ITER downto k+2)    <= (others => '0');
        end generate;

        -- preostali biti ulaza, pomereni za jedan par ulevo
        input_left : if k+1 < C_PAIRS generate
            process(clk)
            begin
                if rising_edge(clk) then
                    if reset = '1' then
                        rad_s(k+1)(2*C_PAIRS-1 downto 2*k+2) <= (others => '0');
                    else
                        rad_s(k+1)(2*C_PAIRS-1 downto 2*k+2) <= rad_s(k)(2*C_PAIRS-3 downto 2*k);
                    end if;
                end if;
            end process;
            rad_s(k+1)(2*k+1 downto 0) <= (others => '0');
        end generate;

        -- ulaz je potrosen: dopisuju se parovi "00"
        input_done : if k+1 >= C_PAIRS generate
            rad_s(k+1) <= (others => '0');
        end generate;
    end generate;

    d_out     <= std_logic_vector(resize(root_s(C_ITER), G_OUT_BW));
    valid_out <= valid_s(C_ITER);

end Behavioral_sqrt_pipelined;
