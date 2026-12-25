----------------------------------------------------------------------------------
-- kick_drift_pipeline: racun jednog prolaza integracije, za jednu osu (x ili y).
--
--   pola koraka brzine (kick):  V' = sat32( V + ((A  + 2^(C_S_KICK-1))  >> C_S_KICK) )
--   korak polozaja (drift):     X' = sat18( X + ((V' + 2^(C_S_DRIFT-1)) >> C_S_DRIFT) )
--
-- Kasnjenje je 4 takta (C_LAT_KICK_DRIFT) i u svakom stepenu je najvise jedno
-- sabiranje posle zaokruzivanja:
--   1: prirastaj brzine    2: V' sa zasicenjem    3: prirastaj polozaja    4: X' sa zasicenjem
--
-- do_kick i do_drift biraju sta se racuna i ne menjaju se tokom prolaza. Kada je neki
-- od njih '0', prirastaj je nula, pa V, odnosno X, prolazi nepromenjen. U spojenom
-- prolazu (oba '1') polozaj koristi vec novu brzinu V', isto kao Pajton model.
--
-- at_limit = '1' znaci da je polozaj posle pomeranja na granici opsega: telo napusta
-- simulaciju, pa mu integrator upisuje masu nula.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;
use work.nbody_integ_pkg.all;

entity kick_drift_pipeline is
    port (
        clk       : in  std_logic;
        reset     : in  std_logic;
        do_kick   : in  std_logic;
        do_drift  : in  std_logic;
        pos_in    : in  signed(C_POS_BW-1 downto 0);        -- X ili Y
        vel_in    : in  signed(C_V_BW-1 downto 0);          -- VX ili VY
        acc_in    : in  signed(C_A_BW-1 downto 0);          -- AX ili AY
        valid_in  : in  std_logic;
        pos_out   : out signed(C_POS_BW-1 downto 0);
        vel_out   : out signed(C_V_BW-1 downto 0);
        at_limit  : out std_logic;
        valid_out : out std_logic
    );
end kick_drift_pipeline;

architecture Behavioral of kick_drift_pipeline is
    constant C_POS_MAX : signed(C_POS_BW-1 downto 0) := to_signed(2**(C_POS_BW-1) - 1, C_POS_BW);
    constant C_POS_MIN : signed(C_POS_BW-1 downto 0) := to_signed(-2**(C_POS_BW-1), C_POS_BW);

    -- prirastaji: zaokruzivanje dodaje jedan bit, a pomeraj ih oduzima
    signal dvel_r : signed(C_A_BW-C_S_KICK downto 0);       -- stepen 1
    signal dpos_r : signed(C_V_BW-C_S_DRIFT downto 0);      -- stepen 3
    -- brzina po stepenima
    signal vel1_r, vel2_r, vel3_r, vel4_r : signed(C_V_BW-1 downto 0);
    -- polozaj ceka svoj prirastaj
    signal pos_d  : std_logic_vector(C_POS_BW-1 downto 0);
    signal pos4_r : signed(C_POS_BW-1 downto 0);
begin

    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                dvel_r <= (others => '0');
                dpos_r <= (others => '0');
                vel1_r <= (others => '0');
                vel2_r <= (others => '0');
                vel3_r <= (others => '0');
                vel4_r <= (others => '0');
                pos4_r <= (others => '0');
            else
                -- 1: A * dt/2
                if do_kick = '1' then
                    dvel_r <= resize(round_shift(acc_in, C_S_KICK), dvel_r'length);
                else
                    dvel_r <= (others => '0');
                end if;
                vel1_r <= vel_in;

                -- 2: nova brzina
                vel2_r <= saturate(resize(vel1_r, C_V_BW+1) + dvel_r, C_V_BW);

                -- 3: V' * dt
                if do_drift = '1' then
                    dpos_r <= resize(round_shift(vel2_r, C_S_DRIFT), dpos_r'length);
                else
                    dpos_r <= (others => '0');
                end if;
                vel3_r <= vel2_r;

                -- 4: nov polozaj
                pos4_r <= saturate(resize(signed(pos_d), C_POS_BW+1) + dpos_r, C_POS_BW);
                vel4_r <= vel3_r;
            end if;
        end if;
    end process;

    pos_delay : entity work.delay_line
        generic map (G_WIDTH => C_POS_BW, G_DELAY => C_LAT_KICK_DRIFT-1, G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in => std_logic_vector(pos_in), d_out => pos_d);

    valid_delay : entity work.delay_line
        generic map (G_WIDTH => 1, G_DELAY => C_LAT_KICK_DRIFT)
        port map (clk => clk, reset => reset, d_in(0) => valid_in, d_out(0) => valid_out);

    pos_out  <= pos4_r;
    vel_out  <= vel4_r;
    at_limit <= '1' when do_drift = '1' and (pos4_r = C_POS_MAX or pos4_r = C_POS_MIN) else '0';

end Behavioral;
