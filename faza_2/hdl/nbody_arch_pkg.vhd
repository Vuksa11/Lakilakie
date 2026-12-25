----------------------------------------------------------------------------------
-- nbody_arch_pkg: konstante i funkcije ove realizacije akceleratora.
--
-- Zadati paket nbody_pkg (formati brojeva, pomeraji, generici korena i deljenja)
-- ostaje nepromenjen. Ovde je samo ono cega u njemu nema:
--   1) kasnjenja faza pajplajna; ovo je jedino mesto na kome se zadaju,
--   2) funkcije za zaokruzivanje i zasicenje.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;

package nbody_arch_pkg is

    ------------------------------------------------------------------------------
    -- 1) Kasnjenja faza pajplajna, u taktovima
    --
    -- Zbog brzine se slobodno mogu povecati C_LAT_SQUARE, C_LAT_R3, C_LAT_K i
    -- C_LAT_C: to su registri iza mnozaca, koje Vivado uvlaci u DSP blokove
    -- (DSP, Digital Signal Processing: gotov mnozac na cipu). Sve linije za
    -- kasnjenje racunaju se iz ovih konstanti, pa se nista drugo ne menja.
    ------------------------------------------------------------------------------
    constant C_LAT_DELTA  : positive := 1;  -- S1:  DX, DY
    constant C_LAT_SQUARE : positive := 2;  -- S2:  DX*DX, DY*DY             (najmanje 1)
    constant C_LAT_R2     : positive := 1;  -- S3:  zbir, pomeraj, EPS2
    constant C_LAT_SQRT   : positive := (C_SQRT_IN_BW + 1) / 2 + C_SQRT_OUT_FRAC;  -- S4: 23
    constant C_LAT_R3     : positive := 2;  -- S5:  R2*R, pomeraj            (najmanje 1)
    constant C_LAT_DIV    : positive := C_DIV_QUOT_BW;                             -- S6: 32
    constant C_LAT_K      : positive := 2;  -- S7:  M*INV, zaokruzivanje     (najmanje 2)
    constant C_LAT_C      : positive := 2;  -- S8:  K*DX, K*DY, zaokruzivanje (najmanje 2)
    constant C_LAT_ACC    : positive := 1;  -- S9:  akumulacija
    constant C_LAT_FORMAT : positive := 1;  -- S10: zaokruzivanje i zasicenje izlaza

    -- ukupno po modulima
    constant C_LAT_DISTANCE     : positive := C_LAT_DELTA + C_LAT_SQUARE + C_LAT_R2;   -- 4
    constant C_LAT_RECIPROCAL   : positive := C_LAT_SQRT + C_LAT_R3 + C_LAT_DIV;       -- 57
    constant C_LAT_CONTRIBUTION : positive := C_LAT_K + C_LAT_C;                       -- 4
    -- od ulaza para do ulaza u akumulator
    constant C_LAT_TO_ACC       : positive := C_LAT_DISTANCE + C_LAT_RECIPROCAL
                                              + C_LAT_CONTRIBUTION;                    -- 65
    -- od poslednjeg para runde do ubrzanja na izlazu lanca
    constant C_LAT_LANE         : positive := C_LAT_TO_ACC + C_LAT_ACC + C_LAT_FORMAT; -- 67

    -- citanje memorije: podatak je dostupan dva takta posle adrese (odeljak 4.5)
    constant C_MEM_LATENCY      : positive := 2;

    -- true : linije za kasnjenje resetuju i podatke (usvojeno, preglednije u simulaciji)
    -- false: podaci se ne resetuju, pa alat umesto registara moze da koristi SRL
    --        (SRL, Shift Register LUT: pomeracki registar u jednoj LUT tabeli)
    constant C_RESET_DATA       : boolean := true;

    ------------------------------------------------------------------------------
    -- Zasicenje reciprocne vrednosti: za R3 <= 2^(40-32) = 256 kolicnik ne staje
    ------------------------------------------------------------------------------
    constant C_R3_SAT : natural := 2 ** (C_DIV_ONE_BIT - C_INV_BW);

    ------------------------------------------------------------------------------
    -- 2) Funkcije
    ------------------------------------------------------------------------------
    -- Zaokruzivanje na najblizi: floor((v + 2^(s-1)) / 2^s). Rezultat ima jedan bit
    -- vise od ulaza, pa se prenos pri dodavanju polovine ne gubi.
    function round_shift(v : signed;   s : natural) return signed;
    function round_shift(v : unsigned; s : natural) return unsigned;

    -- Zasicenje broja sa znakom na bw bita.
    function saturate(v : signed; bw : positive) return signed;

end nbody_arch_pkg;

package body nbody_arch_pkg is

    function round_shift(v : signed; s : natural) return signed is
        variable r : signed(v'length downto 0);
    begin
        r := resize(v, v'length + 1);
        if s > 0 then
            r := r + shift_left(to_signed(1, v'length + 1), s - 1);
        end if;
        return shift_right(r, s);   -- za signed je ovo aritmeticki pomeraj
    end function;

    function round_shift(v : unsigned; s : natural) return unsigned is
        variable r : unsigned(v'length downto 0);
    begin
        r := resize(v, v'length + 1);
        if s > 0 then
            r := r + shift_left(to_unsigned(1, v'length + 1), s - 1);
        end if;
        return shift_right(r, s);
    end function;

    -- Broj staje u bw bita ako su svi odbaceni biti jednaki bitu znaka rezultata.
    function saturate(v : signed; bw : positive) return signed is
        variable a        : signed(v'length-1 downto 0);
        variable r        : signed(bw-1 downto 0);
        variable sign     : std_logic;
        variable overflow : std_logic;
    begin
        a        := v;
        sign     := a(a'high);
        overflow := '0';
        for b in bw-1 to a'high-1 loop
            overflow := overflow or (a(b) xor sign);
        end loop;

        if overflow = '1' then
            r       := (others => not sign);   -- 0111..1 ili 1000..0
            r(bw-1) := sign;
        else
            r := resize(a, bw);
        end if;
        return r;
    end function;

end nbody_arch_pkg;
