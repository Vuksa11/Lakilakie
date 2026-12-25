----------------------------------------------------------------------------------
-- nbody_memory_manager_tb: ko god da je vlasnik porta, zahtevi drugog modula ne smeju da
-- se vide na memorijama. Ulazi su slucajni, a ocekivanja su iz tabele u tacki 15.2.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_integ_pkg.all;
use work.tb_pkg.all;

entity nbody_memory_manager_tb is
end nbody_memory_manager_tb;

architecture Test of nbody_memory_manager_tb is
    constant C_A : natural := 10;
    subtype t_addr is std_logic_vector(C_A-1 downto 0);
    subtype t_word is std_logic_vector(31 downto 0);
    signal owner : std_logic_vector(1 downto 0) := "00";
    signal a_rd, a_wr, i_rd, i_wp, i_wv, i_wz : std_logic := '0';
    signal a_ra, a_wa, i_ra, i_wa : t_addr := (others => '0');
    signal a_ax, a_ay : std_logic_vector(C_A_BW-1 downto 0) := (others => '0');
    signal i_x, i_y   : std_logic_vector(C_POS_BW-1 downto 0) := (others => '0');
    signal i_vx, i_vy : std_logic_vector(C_V_BW-1 downto 0) := (others => '0');
    signal read_en, pos_en, pos_we, mass_en, mass_we, acc_en, acc_we, vel_en, vel_we : std_logic;
    signal pos_addr, mass_addr, acc_addr, vel_addr : t_addr;
    signal x_din, y_din, m_din, ax_din, ay_din, vx_din, vy_din : t_word;
begin
    dut : entity work.nbody_memory_manager
        generic map (G_ADDR_BW => C_A)
        port map (mem_owner => owner, accel_rd_en => a_rd, accel_rd_addr => a_ra,
                  accel_wr_en => a_wr, accel_wr_addr => a_wa, accel_ax => a_ax, accel_ay => a_ay,
                  integ_rd_en => i_rd, integ_rd_addr => i_ra, integ_wr_addr => i_wa,
                  integ_wr_pos_en => i_wp, integ_wr_vel_en => i_wv, integ_wr_mass_zero_en => i_wz,
                  integ_x => i_x, integ_y => i_y, integ_vx => i_vx, integ_vy => i_vy,
                  read_en => read_en, pos_en => pos_en, pos_we => pos_we, pos_addr => pos_addr,
                  x_din => x_din, y_din => y_din, mass_en => mass_en, mass_we => mass_we,
                  mass_addr => mass_addr, m_din => m_din, acc_en => acc_en, acc_we => acc_we,
                  acc_addr => acc_addr, ax_din => ax_din, ay_din => ay_din, vel_en => vel_en,
                  vel_we => vel_we, vel_addr => vel_addr, vx_din => vx_din, vy_din => vy_din);

    process
        variable seed : t_seed := (45, 46);
        variable f    : std_logic_vector(5 downto 0);
        variable ad   : t_addr;
        variable w    : t_word;
        variable p    : std_logic_vector(C_POS_BW-1 downto 0);
        variable o    : natural;
        variable checks, errors : natural := 0;

        procedure check(ok : boolean; message : string) is
        begin
            checks := checks + 1;
            if not ok then
                errors := errors + 1;
                report "GRESKA: " & message severity error;
            end if;
        end procedure;
    begin
        for i in 1 to 3000 loop
            random_natural(seed, 0, 2, o);
            owner <= std_logic_vector(to_unsigned(o, 2));
            random_vector(seed, f);
            a_rd <= f(0);  a_wr <= f(1);
            i_rd <= f(2);
            if f(2) = '0' then          -- integrator nikad ne cita i upisuje u istom taktu
                i_wp <= f(3);  i_wv <= f(4);  i_wz <= f(5) and f(3);
            else
                i_wp <= '0';   i_wv <= '0';   i_wz <= '0';
            end if;
            random_vector(seed, ad);  a_ra <= ad;
            random_vector(seed, ad);  a_wa <= ad;
            random_vector(seed, ad);  i_ra <= ad;
            random_vector(seed, ad);  i_wa <= ad;
            random_vector(seed, w);   a_ax <= w;
            random_vector(seed, w);   a_ay <= w;
            random_vector(seed, w);   i_vx <= w;
            random_vector(seed, w);   i_vy <= w;
            random_vector(seed, p);   i_x  <= p;
            random_vector(seed, p);   i_y  <= p;
            wait for 10 ns;

            check(pos_en = '1' or pos_we = '0', "upis u x, y bez dozvole");
            check(mass_en = '1' or mass_we = '0', "upis u m bez dozvole");
            check(acc_en = '1' or acc_we = '0', "upis u ax, ay bez dozvole");
            check(vel_en = '1' or vel_we = '0', "upis u vx, vy bez dozvole");
            check(m_din = X"00000000", "u memoriju m sme da se upise samo nula");
            if owner = C_OWNER_ACCEL then
                check(pos_we = '0' and mass_we = '0' and vel_en = '0', "akcelerator menja x, y, m ili v");
                check(read_en = a_rd and pos_en = a_rd and mass_en = a_rd, "citanje akceleratora");
                check(a_rd = '0' or (pos_addr = a_ra and mass_addr = a_ra), "adresa citanja");
                check(acc_we = a_wr, "upis ubrzanja");
                check(a_wr = '0' or (acc_addr = a_wa and ax_din = a_ax and ay_din = a_ay),
                      "podatak ili adresa ubrzanja");
            elsif owner = C_OWNER_INTEG then
                check(acc_we = '0', "integrator menja ax, ay");
                check(read_en = i_rd, "dozvola izlaznih registara");
                check(i_rd = '0' or (pos_en = '1' and vel_en = '1' and acc_en = '1' and pos_addr = i_ra
                      and vel_addr = i_ra and acc_addr = i_ra), "citanje integratora");
                check(pos_we = i_wp and vel_we = i_wv and mass_we = i_wz, "dozvole upisa integratora");
                check(i_wp = '0' or (pos_addr = i_wa and x_din(C_POS_BW-1 downto 0) = i_x
                      and y_din(C_POS_BW-1 downto 0) = i_y), "upis polozaja");
                -- gornji biti moraju da budu kopije znaka
                check(signed(x_din) = signed(i_x) and signed(y_din) = signed(i_y), "prosirenje znaka");
                check(i_wv = '0' or (vel_addr = i_wa and vx_din = i_vx and vy_din = i_vy), "upis brzina");
                check(i_wz = '0' or mass_addr = i_wa, "adresa brisanja mase");
            else
                check(read_en = '0' and pos_en = '0' and mass_en = '0' and acc_en = '0'
                      and vel_en = '0', "memorija aktivna bez vlasnika");
            end if;
        end loop;
        finish("nbody_memory_manager_tb", checks, errors);
        wait;
    end process;
end Test;
