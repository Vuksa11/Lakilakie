----------------------------------------------------------------------------------
-- nbody_memory_manager: port B svih memorija dodeljuje akceleratoru ili integratoru.
--
--   memorija | ACCEL                    | INTEG
--   ---------+--------------------------+------------------------------------------
--   x, y     | citanje                  | citanje i upis polozaja (prosirenje znaka)
--   m        | citanje                  | upis nule kada telo napusti simulaciju
--   ax, ay   | upis ubrzanja            | citanje
--   vx, vy   | ne koristi se            | citanje i upis brzina
--
-- Modul je kombinacioni, nema registara. Kada je vlasnik NONE, nijedna memorija nije
-- aktivna. Zahtevi modula koji nije vlasnik nemaju uticaja.
--
-- Adrese su adrese reci (redni broj tela); u bajtovske ih pretvara omotac. read_en je
-- dozvola za izlazne registre memorija u omotacu, isto kao rd_en u osnovnoj verziji.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_integ_pkg.all;

entity nbody_memory_manager is
    generic (
        G_ADDR_BW : natural := 10
    );
    port (
        mem_owner             : in  std_logic_vector(1 downto 0);
        -- zahtevi modula nbody_accel
        accel_rd_en           : in  std_logic;
        accel_rd_addr         : in  std_logic_vector(G_ADDR_BW-1 downto 0);
        accel_wr_en           : in  std_logic;
        accel_wr_addr         : in  std_logic_vector(G_ADDR_BW-1 downto 0);
        accel_ax, accel_ay    : in  std_logic_vector(C_A_BW-1 downto 0);
        -- zahtevi modula nbody_integrator
        integ_rd_en           : in  std_logic;
        integ_rd_addr         : in  std_logic_vector(G_ADDR_BW-1 downto 0);
        integ_wr_addr         : in  std_logic_vector(G_ADDR_BW-1 downto 0);
        integ_wr_pos_en       : in  std_logic;
        integ_wr_vel_en       : in  std_logic;
        integ_wr_mass_zero_en : in  std_logic;
        integ_x, integ_y      : in  std_logic_vector(C_POS_BW-1 downto 0);
        integ_vx, integ_vy    : in  std_logic_vector(C_V_BW-1 downto 0);
        -- izlazni registri memorija
        read_en               : out std_logic;
        -- memorije x i y
        pos_en                : out std_logic;
        pos_we                : out std_logic;
        pos_addr              : out std_logic_vector(G_ADDR_BW-1 downto 0);
        x_din, y_din          : out std_logic_vector(31 downto 0);
        -- memorija m
        mass_en               : out std_logic;
        mass_we               : out std_logic;
        mass_addr             : out std_logic_vector(G_ADDR_BW-1 downto 0);
        m_din                 : out std_logic_vector(31 downto 0);
        -- memorije ax i ay
        acc_en                : out std_logic;
        acc_we                : out std_logic;
        acc_addr              : out std_logic_vector(G_ADDR_BW-1 downto 0);
        ax_din, ay_din        : out std_logic_vector(31 downto 0);
        -- memorije vx i vy
        vel_en                : out std_logic;
        vel_we                : out std_logic;
        vel_addr              : out std_logic_vector(G_ADDR_BW-1 downto 0);
        vx_din, vy_din        : out std_logic_vector(31 downto 0)
    );
end nbody_memory_manager;

architecture Behavioral of nbody_memory_manager is
begin

    process(mem_owner,
            accel_rd_en, accel_rd_addr, accel_wr_en, accel_wr_addr,
            integ_rd_en, integ_rd_addr, integ_wr_addr,
            integ_wr_pos_en, integ_wr_vel_en, integ_wr_mass_zero_en)
    begin
        -- bez vlasnika nema ni citanja ni upisa
        read_en   <= '0';
        pos_en    <= '0';
        pos_we    <= '0';
        pos_addr  <= (others => '0');
        mass_en   <= '0';
        mass_we   <= '0';
        mass_addr <= (others => '0');
        acc_en    <= '0';
        acc_we    <= '0';
        acc_addr  <= (others => '0');
        vel_en    <= '0';
        vel_we    <= '0';
        vel_addr  <= (others => '0');

        if mem_owner = C_OWNER_ACCEL then
            read_en   <= accel_rd_en;
            pos_en    <= accel_rd_en;
            pos_addr  <= accel_rd_addr;
            mass_en   <= accel_rd_en;
            mass_addr <= accel_rd_addr;
            acc_en    <= accel_wr_en;
            acc_we    <= accel_wr_en;
            acc_addr  <= accel_wr_addr;

        elsif mem_owner = C_OWNER_INTEG then
            read_en   <= integ_rd_en;

            pos_en    <= integ_rd_en or integ_wr_pos_en;
            pos_we    <= integ_wr_pos_en;
            if integ_wr_pos_en = '1' then
                pos_addr <= integ_wr_addr;
            else
                pos_addr <= integ_rd_addr;
            end if;

            vel_en    <= integ_rd_en or integ_wr_vel_en;
            vel_we    <= integ_wr_vel_en;
            if integ_wr_vel_en = '1' then
                vel_addr <= integ_wr_addr;
            else
                vel_addr <= integ_rd_addr;
            end if;

            mass_en   <= integ_wr_mass_zero_en;
            mass_we   <= integ_wr_mass_zero_en;
            mass_addr <= integ_wr_addr;

            acc_en    <= integ_rd_en;
            acc_addr  <= integ_rd_addr;
        end if;
    end process;

    -- Podaci za upis ne zavise od vlasnika, jer svaku memoriju upisuje samo jedan modul.
    -- Sve vrednosti su u memoriji 32-bitne; polozaji se prosiruju znakom.
    x_din  <= std_logic_vector(resize(signed(integ_x), 32));
    y_din  <= std_logic_vector(resize(signed(integ_y), 32));
    m_din  <= (others => '0');
    ax_din <= std_logic_vector(resize(signed(accel_ax), 32));
    ay_din <= std_logic_vector(resize(signed(accel_ay), 32));
    vx_din <= std_logic_vector(resize(signed(integ_vx), 32));
    vy_din <= std_logic_vector(resize(signed(integ_vy), 32));

end Behavioral;
