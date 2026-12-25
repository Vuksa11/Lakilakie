----------------------------------------------------------------------------------
-- nbody_integ_pkg: konstante za integraciju u hardveru (tekst zadatka, odeljak 6.2).
--
-- Koriste ga samo integrator, glavni kontroler, memorijski menadzer i prosireni omotac.
-- Akcelerator nbody_accel ne zavisi od njega. Formati i pomeraji imaju ista imena kao u
-- nbody_model.py, sa prefiksom C_.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use work.nbody_pkg.all;

package nbody_integ_pkg is

    ------------------------------------------------------------------------------
    -- Formati i pomeraji
    ------------------------------------------------------------------------------
    constant C_F_V     : natural := 24;     -- VX, VY    Q8.24  sa znakom
    constant C_V_BW    : natural := 32;
    constant C_DT_EXP  : natural := 9;      -- vremenski korak dt = 2^-9
    constant C_S_KICK  : natural := C_F_A + C_DT_EXP + 1 - C_F_V;  -- 6:  A * dt/2
    constant C_S_DRIFT : natural := C_F_V + C_DT_EXP - C_F_POS;    -- 17: V * dt
    constant C_K_STEPS_BW : natural := 16;  -- broj koraka K, 1 .. 65535

    constant C_LAT_KICK_DRIFT : positive := 4;  -- kasnjenje modula kick_drift_pipeline

    ------------------------------------------------------------------------------
    -- Oznake
    ------------------------------------------------------------------------------
    -- prolaz integratora: bit 0 = pola koraka brzine (kick), bit 1 = korak polozaja (drift)
    constant C_PASS_KICK       : std_logic_vector(1 downto 0) := "01";
    constant C_PASS_DRIFT      : std_logic_vector(1 downto 0) := "10";
    constant C_PASS_KICK_DRIFT : std_logic_vector(1 downto 0) := "11";  -- spojeni prolaz

    -- vlasnik porta B memorija
    constant C_OWNER_NONE  : std_logic_vector(1 downto 0) := "00";
    constant C_OWNER_ACCEL : std_logic_vector(1 downto 0) := "01";
    constant C_OWNER_INTEG : std_logic_vector(1 downto 0) := "10";

end nbody_integ_pkg;
