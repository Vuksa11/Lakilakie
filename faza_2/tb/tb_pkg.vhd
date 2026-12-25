----------------------------------------------------------------------------------
-- tb_pkg: pomocne procedure za testbenceve (samo simulacija).
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use IEEE.MATH_REAL.ALL;
use STD.TEXTIO.ALL;

package tb_pkg is

    constant C_CLK_PERIOD : time := 10 ns;

    -- stanje generatora slucajnih brojeva; svaki proces ima svoje
    type t_seed is record
        s1, s2 : positive;
    end record;

    -- slucajan ceo broj iz opsega low .. high
    procedure random_natural(seed : inout t_seed; low, high : in natural; n : out natural);
    -- slucajan vektor bita
    procedure random_vector(seed : inout t_seed; v : out std_logic_vector);
    -- '1' sa verovatnocom od percent procenata
    procedure random_bit(seed : inout t_seed; percent : in natural; b : out std_logic);

    -- cita sledeci binarni broj iz reda fajla
    procedure read_vector(l : inout line; v : out std_logic_vector);
    procedure read_bit(l : inout line; b : out std_logic);

    -- binarni zapis za poruke
    function image(v : std_logic_vector) return string;

    -- Zavrsna poruka testa. Skripta sim/run_tests.py trazi tekst "REZULTAT: OK"; test bez
    -- ijedne obavljene provere smatra se neuspesnim.
    procedure finish(name : in string; checks, errors : in natural);

end tb_pkg;

package body tb_pkg is

    procedure random_natural(seed : inout t_seed; low, high : in natural; n : out natural) is
        variable r : real;
    begin
        uniform(seed.s1, seed.s2, r);
        n := low + integer(floor(r * real(high - low + 1)));
    end procedure;

    procedure random_vector(seed : inout t_seed; v : out std_logic_vector) is
        variable r     : real;
        variable chunk : unsigned(15 downto 0);
        variable res   : std_logic_vector(v'length-1 downto 0);
    begin
        for i in res'range loop
            if i mod 16 = (res'length-1) mod 16 or i = res'high then
                uniform(seed.s1, seed.s2, r);
                chunk := to_unsigned(integer(floor(r * 65536.0)), 16);
            end if;
            res(i) := chunk(i mod 16);
        end loop;
        v := res;
    end procedure;

    procedure random_bit(seed : inout t_seed; percent : in natural; b : out std_logic) is
        variable n : natural;
    begin
        random_natural(seed, 0, 99, n);
        if n < percent then
            b := '1';
        else
            b := '0';
        end if;
    end procedure;

    procedure read_vector(l : inout line; v : out std_logic_vector) is
        variable b : bit_vector(v'length-1 downto 0);
    begin
        read(l, b);
        v := to_stdlogicvector(b);
    end procedure;

    procedure read_bit(l : inout line; b : out std_logic) is
        variable v : bit;
    begin
        read(l, v);
        b := to_stdulogic(v);
    end procedure;

    function image(v : std_logic_vector) return string is
        variable a : std_logic_vector(1 to v'length);
        variable s : string(1 to v'length);
    begin
        a := v;
        for i in a'range loop
            case a(i) is
                when '0'    => s(i) := '0';
                when '1'    => s(i) := '1';
                when 'U'    => s(i) := 'U';
                when 'X'    => s(i) := 'X';
                when others => s(i) := '-';
            end case;
        end loop;
        return s;
    end function;

    procedure finish(name : in string; checks, errors : in natural) is
    begin
        if errors = 0 and checks > 0 then
            report "REZULTAT: OK " & name & ", provera: " & integer'image(checks) severity note;
        else
            report "REZULTAT: GRESKA " & name & ", provera: " & integer'image(checks)
                 & ", gresaka: " & integer'image(errors) severity error;
        end if;
    end procedure;

end tb_pkg;
