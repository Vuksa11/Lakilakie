-- traffic_light.vhd
-- Kontroler semafora - masina stanja (Lab vezba, prvi deo)
library ieee;
use ieee.std_logic_1164.all;

entity traffic_light is
    port (
        clk   : in  std_logic;
        reset : in  std_logic;   -- aktivan u logickoj jedinici
        rc    : out std_logic;   -- crveno za vozila
        yc    : out std_logic;   -- zuto za vozila
        gc    : out std_logic;   -- zeleno za vozila
        rp    : out std_logic;   -- crveno za pesake
        gp    : out std_logic    -- zeleno za pesake
    );
end entity traffic_light;

architecture behavioral of traffic_light is

    -- Broj taktova u jednoj sekundi:
    --   8           -> simulacija (takt 8 Hz)
    --   125_000_000 -> hardver (Arty Z7-20, takt 125 MHz)
    constant C_SECOND : integer := 8;

    type state_t is (redRed1, redGreen, redRed2, redYellowRed, greenRed, yellowRed);
    signal state : state_t := redRed1;

    signal counter : integer range 0 to 9 * C_SECOND := 0;

begin

    -- Sekvencijalni deo: prelazi stanja i brojanje vremena
    process (clk, reset)
    begin
        if reset = '1' then
            state   <= redRed1;
            counter <= 0;
        elsif rising_edge(clk) then
            counter <= counter + 1;
            case state is
                when redRed1 =>                          -- 2 s
                    if counter = 2 * C_SECOND - 1 then
                        state   <= redGreen;
                        counter <= 0;
                    end if;
                when redGreen =>                         -- 7 s
                    if counter = 7 * C_SECOND - 1 then
                        state   <= redRed2;
                        counter <= 0;
                    end if;
                when redRed2 =>                          -- 2 s
                    if counter = 2 * C_SECOND - 1 then
                        state   <= redYellowRed;
                        counter <= 0;
                    end if;
                when redYellowRed =>                     -- 1 s
                    if counter = 1 * C_SECOND - 1 then
                        state   <= greenRed;
                        counter <= 0;
                    end if;
                when greenRed =>                         -- 9 s
                    if counter = 9 * C_SECOND - 1 then
                        state   <= yellowRed;
                        counter <= 0;
                    end if;
                when yellowRed =>                        -- 1 s
                    if counter = 1 * C_SECOND - 1 then
                        state   <= redRed1;
                        counter <= 0;
                    end if;
            end case;
        end if;
    end process;

    -- Kombinacioni deo: izlazi zavise samo od stanja (Moore)
    process (state)
    begin
        rc <= '0'; yc <= '0'; gc <= '0'; rp <= '0'; gp <= '0';
        case state is
            when redRed1      => rc <= '1';             rp <= '1';
            when redGreen     => rc <= '1';             gp <= '1';
            when redRed2      => rc <= '1';             rp <= '1';
            when redYellowRed => rc <= '1'; yc <= '1';  rp <= '1';
            when greenRed     => gc <= '1';             rp <= '1';
            when yellowRed    => yc <= '1';             rp <= '1';
        end case;
    end process;

end architecture behavioral;
