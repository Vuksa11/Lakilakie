-- traffic_light_tb.vhd
-- Testbench za kontroler semafora (takt 8 Hz, C_SECOND = 8)
library ieee;
use ieee.std_logic_1164.all;

entity traffic_light_tb is
end entity traffic_light_tb;

architecture sim of traffic_light_tb is

    constant T_CLK : time := 125 ms;    -- 8 Hz

    signal clk   : std_logic := '0';
    signal reset : std_logic := '1';
    signal rc, yc, gc, rp, gp : std_logic;
    signal sim_done : boolean := false;

    -- ocekuje zadate izlaze i proverava da traju tacno dur
    procedure check_phase (
        constant name : in string;
        constant dur  : in time;
        constant e_rc, e_yc, e_gc, e_rp, e_gp : in std_logic;
        signal s_rc, s_yc, s_gc, s_rp, s_gp : in std_logic) is
    begin
        assert s_rc = e_rc and s_yc = e_yc and s_gc = e_gc and s_rp = e_rp and s_gp = e_gp
            report "Pogresni izlazi u stanju " & name severity error;
        -- poslednja provera pola takta pre kraja faze (pre ivice prelaza)
        wait for dur - T_CLK / 2;
        assert s_rc = e_rc and s_yc = e_yc and s_gc = e_gc and s_rp = e_rp and s_gp = e_gp
            report "Stanje " & name & " krace od ocekivanog" severity error;
        wait for T_CLK / 2;
        report "OK: " & name;
    end procedure;

begin

    dut : entity work.traffic_light
        port map (clk => clk, reset => reset,
                  rc => rc, yc => yc, gc => gc, rp => rp, gp => gp);

    clk <= not clk after T_CLK / 2 when not sim_done else '0';

    stim : process
    begin
        reset <= '1';
        wait for 3 * T_CLK;
        wait until falling_edge(clk);
        reset <= '0';
        -- provere radimo cetvrtinu takta posle rastuce ivice,
        -- da ne bi padale tacno na ivicu na kojoj se menja stanje
        wait for T_CLK / 2 + T_CLK / 4;

        -- dva puna ciklusa semafora (2 x 22 s)
        for i in 1 to 2 loop
            -- u prvom prolazu je jedan takt redRed1 vec "potrosen"
            -- (prva ivica posle reseta), pa preostaje 2 s - T_CLK
            if i = 1 then
                check_phase("redRed1",  2 sec - T_CLK, '1','0','0','1','0', rc,yc,gc,rp,gp);
            else
                check_phase("redRed1",  2 sec, '1','0','0','1','0', rc,yc,gc,rp,gp);
            end if;
            check_phase("redGreen",     7 sec, '1','0','0','0','1', rc,yc,gc,rp,gp);
            check_phase("redRed2",      2 sec, '1','0','0','1','0', rc,yc,gc,rp,gp);
            check_phase("redYellowRed", 1 sec, '1','1','0','1','0', rc,yc,gc,rp,gp);
            check_phase("greenRed",     9 sec, '0','0','1','1','0', rc,yc,gc,rp,gp);
            check_phase("yellowRed",    1 sec, '0','1','0','1','0', rc,yc,gc,rp,gp);
        end loop;

        -- reset usred rada: povratak u redRed1
        wait for 5 sec;               -- usred redGreen
        reset <= '1';
        wait for 1 ns;
        assert rc = '1' and rp = '1' and gp = '0'
            report "Reset ne vraca u redRed1" severity error;
        wait for 2 * T_CLK;
        reset <= '0';
        wait for 3 sec;

        report "Simulacija zavrsena." severity note;
        sim_done <= true;
        wait;
    end process;

end architecture sim;
