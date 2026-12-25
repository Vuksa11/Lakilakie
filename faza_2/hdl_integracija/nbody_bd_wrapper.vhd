----------------------------------------------------------------------------------
-- nbody_bd_wrapper: PROSIRENI omotac za nadogradnje iz faze 2 (odeljci 6.1 i 6.2).
--
-- Napravljen je od datog omotaca (hdl/nbody_bd_wrapper.vhd). Isti su naziv, postojeci
-- portovi i atributi, a novo je:
--   * dve memorije za brzine, vx i vy, povezane kao i ostale,
--   * portovi memorija x, y i m sada i upisuju, a ax i ay se i citaju,
--   * gpio_ctrl: bit 0 = start
--                bit 1 = rezim (0 = samo ubrzanja, 1 = integracija)
--                bitovi 31..16 = broj koraka K, 1 .. 65535
--   * generici za broj lanaca, nacin prenosa i integrator.
-- Ostali registri su isti: gpio_n, gpio_eps2, gpio_status (bit 0 = done, bit 1 = busy)
-- i gpio_cycles. U rezimu 0 sistem radi isto kao sa datim omotacem.
--
--   gpio --> nbody_sim_controller --+--> nbody_accel      --+
--                    |              +--> nbody_integrator --+--> nbody_memory_manager
--                    +------------------ vlasnik porta B ----------------^      |
--                                                                               v
--             x, y, m, vx, vy, ax, ay  <-- izlazni registri <-- port B svih memorija
--
-- * Blok memorija ima kasnjenje jedan takt, a drugi takt je izlazni registar u ovom
--   fajlu, kao i u datom omotacu. Registri rade samo dok je read_en = '1'.
-- * Adresa memorije je bajtovska (redni broj tela * 4), podatak ima 32 bita, a dozvola
--   upisa 4 bita, po jedan za svaki bajt.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_integ_pkg.all;

entity nbody_bd_wrapper is
    generic (
        G_ADDR_BW       : natural  := 10;
        G_P             : positive := 1;       -- broj procesnih lanaca
        G_SYSTOLIC      : boolean  := false;   -- true: sistolicki prenos tela j
        G_BLOCK_SIZE    : positive := 16;      -- velicina bloka integratora
        G_COMBINED_PASS : boolean  := false    -- true: kick i drift u jednom prolazu
    );
    port (
        clk         : in  std_logic;
        resetn      : in  std_logic;   -- aktivan na '0' (peripheral_aresetn)
        gpio_ctrl   : in  std_logic_vector(31 downto 0);  -- start, rezim, broj koraka K
        gpio_n      : in  std_logic_vector(31 downto 0);
        gpio_eps2   : in  std_logic_vector(31 downto 0);
        gpio_status : out std_logic_vector(31 downto 0);
        gpio_cycles : out std_logic_vector(31 downto 0);
        -- BRAM X (citanje i upis)
        bram_x_clk  : out std_logic;
        bram_x_rst  : out std_logic;
        bram_x_en   : out std_logic;
        bram_x_we   : out std_logic_vector(3 downto 0);
        bram_x_addr : out std_logic_vector(31 downto 0);
        bram_x_din  : out std_logic_vector(31 downto 0);
        bram_x_dout : in  std_logic_vector(31 downto 0);
        -- BRAM Y (citanje i upis)
        bram_y_clk  : out std_logic;
        bram_y_rst  : out std_logic;
        bram_y_en   : out std_logic;
        bram_y_we   : out std_logic_vector(3 downto 0);
        bram_y_addr : out std_logic_vector(31 downto 0);
        bram_y_din  : out std_logic_vector(31 downto 0);
        bram_y_dout : in  std_logic_vector(31 downto 0);
        -- BRAM M (citanje i upis nule)
        bram_m_clk  : out std_logic;
        bram_m_rst  : out std_logic;
        bram_m_en   : out std_logic;
        bram_m_we   : out std_logic_vector(3 downto 0);
        bram_m_addr : out std_logic_vector(31 downto 0);
        bram_m_din  : out std_logic_vector(31 downto 0);
        bram_m_dout : in  std_logic_vector(31 downto 0);
        -- BRAM AX (upis i citanje)
        bram_ax_clk  : out std_logic;
        bram_ax_rst  : out std_logic;
        bram_ax_en   : out std_logic;
        bram_ax_we   : out std_logic_vector(3 downto 0);
        bram_ax_addr : out std_logic_vector(31 downto 0);
        bram_ax_din  : out std_logic_vector(31 downto 0);
        bram_ax_dout : in  std_logic_vector(31 downto 0);
        -- BRAM AY (upis i citanje)
        bram_ay_clk  : out std_logic;
        bram_ay_rst  : out std_logic;
        bram_ay_en   : out std_logic;
        bram_ay_we   : out std_logic_vector(3 downto 0);
        bram_ay_addr : out std_logic_vector(31 downto 0);
        bram_ay_din  : out std_logic_vector(31 downto 0);
        bram_ay_dout : in  std_logic_vector(31 downto 0);
        -- BRAM VX (citanje i upis)
        bram_vx_clk  : out std_logic;
        bram_vx_rst  : out std_logic;
        bram_vx_en   : out std_logic;
        bram_vx_we   : out std_logic_vector(3 downto 0);
        bram_vx_addr : out std_logic_vector(31 downto 0);
        bram_vx_din  : out std_logic_vector(31 downto 0);
        bram_vx_dout : in  std_logic_vector(31 downto 0);
        -- BRAM VY (citanje i upis)
        bram_vy_clk  : out std_logic;
        bram_vy_rst  : out std_logic;
        bram_vy_en   : out std_logic;
        bram_vy_we   : out std_logic_vector(3 downto 0);
        bram_vy_addr : out std_logic_vector(31 downto 0);
        bram_vy_din  : out std_logic_vector(31 downto 0);
        bram_vy_dout : in  std_logic_vector(31 downto 0)
    );

    attribute X_INTERFACE_INFO : string;
    attribute X_INTERFACE_PARAMETER : string;
    attribute X_INTERFACE_MODE : string;
    attribute X_INTERFACE_INFO of bram_x_clk  : signal is "xilinx.com:interface:bram:1.0 BRAM_X CLK";
    attribute X_INTERFACE_INFO of bram_x_rst  : signal is "xilinx.com:interface:bram:1.0 BRAM_X RST";
    attribute X_INTERFACE_INFO of bram_x_en   : signal is "xilinx.com:interface:bram:1.0 BRAM_X EN";
    attribute X_INTERFACE_INFO of bram_x_we   : signal is "xilinx.com:interface:bram:1.0 BRAM_X WE";
    attribute X_INTERFACE_INFO of bram_x_addr : signal is "xilinx.com:interface:bram:1.0 BRAM_X ADDR";
    attribute X_INTERFACE_INFO of bram_x_din  : signal is "xilinx.com:interface:bram:1.0 BRAM_X DIN";
    attribute X_INTERFACE_INFO of bram_x_dout : signal is "xilinx.com:interface:bram:1.0 BRAM_X DOUT";
    attribute X_INTERFACE_PARAMETER of bram_x_clk : signal is "MASTER_TYPE BRAM_CTRL,MEM_WIDTH 32,MEM_ECC NONE,READ_LATENCY 1";
    attribute X_INTERFACE_MODE of bram_x_clk : signal is "master";  -- omotac je master (kao BRAM kontroler)
    attribute X_INTERFACE_INFO of bram_y_clk  : signal is "xilinx.com:interface:bram:1.0 BRAM_Y CLK";
    attribute X_INTERFACE_INFO of bram_y_rst  : signal is "xilinx.com:interface:bram:1.0 BRAM_Y RST";
    attribute X_INTERFACE_INFO of bram_y_en   : signal is "xilinx.com:interface:bram:1.0 BRAM_Y EN";
    attribute X_INTERFACE_INFO of bram_y_we   : signal is "xilinx.com:interface:bram:1.0 BRAM_Y WE";
    attribute X_INTERFACE_INFO of bram_y_addr : signal is "xilinx.com:interface:bram:1.0 BRAM_Y ADDR";
    attribute X_INTERFACE_INFO of bram_y_din  : signal is "xilinx.com:interface:bram:1.0 BRAM_Y DIN";
    attribute X_INTERFACE_INFO of bram_y_dout : signal is "xilinx.com:interface:bram:1.0 BRAM_Y DOUT";
    attribute X_INTERFACE_PARAMETER of bram_y_clk : signal is "MASTER_TYPE BRAM_CTRL,MEM_WIDTH 32,MEM_ECC NONE,READ_LATENCY 1";
    attribute X_INTERFACE_MODE of bram_y_clk : signal is "master";  -- omotac je master (kao BRAM kontroler)
    attribute X_INTERFACE_INFO of bram_m_clk  : signal is "xilinx.com:interface:bram:1.0 BRAM_M CLK";
    attribute X_INTERFACE_INFO of bram_m_rst  : signal is "xilinx.com:interface:bram:1.0 BRAM_M RST";
    attribute X_INTERFACE_INFO of bram_m_en   : signal is "xilinx.com:interface:bram:1.0 BRAM_M EN";
    attribute X_INTERFACE_INFO of bram_m_we   : signal is "xilinx.com:interface:bram:1.0 BRAM_M WE";
    attribute X_INTERFACE_INFO of bram_m_addr : signal is "xilinx.com:interface:bram:1.0 BRAM_M ADDR";
    attribute X_INTERFACE_INFO of bram_m_din  : signal is "xilinx.com:interface:bram:1.0 BRAM_M DIN";
    attribute X_INTERFACE_INFO of bram_m_dout : signal is "xilinx.com:interface:bram:1.0 BRAM_M DOUT";
    attribute X_INTERFACE_PARAMETER of bram_m_clk : signal is "MASTER_TYPE BRAM_CTRL,MEM_WIDTH 32,MEM_ECC NONE,READ_LATENCY 1";
    attribute X_INTERFACE_MODE of bram_m_clk : signal is "master";  -- omotac je master (kao BRAM kontroler)
    attribute X_INTERFACE_INFO of bram_ax_clk  : signal is "xilinx.com:interface:bram:1.0 BRAM_AX CLK";
    attribute X_INTERFACE_INFO of bram_ax_rst  : signal is "xilinx.com:interface:bram:1.0 BRAM_AX RST";
    attribute X_INTERFACE_INFO of bram_ax_en   : signal is "xilinx.com:interface:bram:1.0 BRAM_AX EN";
    attribute X_INTERFACE_INFO of bram_ax_we   : signal is "xilinx.com:interface:bram:1.0 BRAM_AX WE";
    attribute X_INTERFACE_INFO of bram_ax_addr : signal is "xilinx.com:interface:bram:1.0 BRAM_AX ADDR";
    attribute X_INTERFACE_INFO of bram_ax_din  : signal is "xilinx.com:interface:bram:1.0 BRAM_AX DIN";
    attribute X_INTERFACE_INFO of bram_ax_dout : signal is "xilinx.com:interface:bram:1.0 BRAM_AX DOUT";
    attribute X_INTERFACE_PARAMETER of bram_ax_clk : signal is "MASTER_TYPE BRAM_CTRL,MEM_WIDTH 32,MEM_ECC NONE,READ_LATENCY 1";
    attribute X_INTERFACE_MODE of bram_ax_clk : signal is "master";  -- omotac je master (kao BRAM kontroler)
    attribute X_INTERFACE_INFO of bram_ay_clk  : signal is "xilinx.com:interface:bram:1.0 BRAM_AY CLK";
    attribute X_INTERFACE_INFO of bram_ay_rst  : signal is "xilinx.com:interface:bram:1.0 BRAM_AY RST";
    attribute X_INTERFACE_INFO of bram_ay_en   : signal is "xilinx.com:interface:bram:1.0 BRAM_AY EN";
    attribute X_INTERFACE_INFO of bram_ay_we   : signal is "xilinx.com:interface:bram:1.0 BRAM_AY WE";
    attribute X_INTERFACE_INFO of bram_ay_addr : signal is "xilinx.com:interface:bram:1.0 BRAM_AY ADDR";
    attribute X_INTERFACE_INFO of bram_ay_din  : signal is "xilinx.com:interface:bram:1.0 BRAM_AY DIN";
    attribute X_INTERFACE_INFO of bram_ay_dout : signal is "xilinx.com:interface:bram:1.0 BRAM_AY DOUT";
    attribute X_INTERFACE_PARAMETER of bram_ay_clk : signal is "MASTER_TYPE BRAM_CTRL,MEM_WIDTH 32,MEM_ECC NONE,READ_LATENCY 1";
    attribute X_INTERFACE_MODE of bram_ay_clk : signal is "master";  -- omotac je master (kao BRAM kontroler)
    attribute X_INTERFACE_INFO of bram_vx_clk  : signal is "xilinx.com:interface:bram:1.0 BRAM_VX CLK";
    attribute X_INTERFACE_INFO of bram_vx_rst  : signal is "xilinx.com:interface:bram:1.0 BRAM_VX RST";
    attribute X_INTERFACE_INFO of bram_vx_en   : signal is "xilinx.com:interface:bram:1.0 BRAM_VX EN";
    attribute X_INTERFACE_INFO of bram_vx_we   : signal is "xilinx.com:interface:bram:1.0 BRAM_VX WE";
    attribute X_INTERFACE_INFO of bram_vx_addr : signal is "xilinx.com:interface:bram:1.0 BRAM_VX ADDR";
    attribute X_INTERFACE_INFO of bram_vx_din  : signal is "xilinx.com:interface:bram:1.0 BRAM_VX DIN";
    attribute X_INTERFACE_INFO of bram_vx_dout : signal is "xilinx.com:interface:bram:1.0 BRAM_VX DOUT";
    attribute X_INTERFACE_PARAMETER of bram_vx_clk : signal is "MASTER_TYPE BRAM_CTRL,MEM_WIDTH 32,MEM_ECC NONE,READ_LATENCY 1";
    attribute X_INTERFACE_MODE of bram_vx_clk : signal is "master";  -- omotac je master (kao BRAM kontroler)
    attribute X_INTERFACE_INFO of bram_vy_clk  : signal is "xilinx.com:interface:bram:1.0 BRAM_VY CLK";
    attribute X_INTERFACE_INFO of bram_vy_rst  : signal is "xilinx.com:interface:bram:1.0 BRAM_VY RST";
    attribute X_INTERFACE_INFO of bram_vy_en   : signal is "xilinx.com:interface:bram:1.0 BRAM_VY EN";
    attribute X_INTERFACE_INFO of bram_vy_we   : signal is "xilinx.com:interface:bram:1.0 BRAM_VY WE";
    attribute X_INTERFACE_INFO of bram_vy_addr : signal is "xilinx.com:interface:bram:1.0 BRAM_VY ADDR";
    attribute X_INTERFACE_INFO of bram_vy_din  : signal is "xilinx.com:interface:bram:1.0 BRAM_VY DIN";
    attribute X_INTERFACE_INFO of bram_vy_dout : signal is "xilinx.com:interface:bram:1.0 BRAM_VY DOUT";
    attribute X_INTERFACE_PARAMETER of bram_vy_clk : signal is "MASTER_TYPE BRAM_CTRL,MEM_WIDTH 32,MEM_ECC NONE,READ_LATENCY 1";
    attribute X_INTERFACE_MODE of bram_vy_clk : signal is "master";  -- omotac je master (kao BRAM kontroler)
end nbody_bd_wrapper;

architecture Structural of nbody_bd_wrapper is
    signal reset        : std_logic;
    -- glavna masina stanja
    signal busy, done   : std_logic;
    signal cycles       : std_logic_vector(31 downto 0);
    signal n_latched    : std_logic_vector(G_ADDR_BW downto 0);
    signal eps2_latched : std_logic_vector(C_R2_BW-1 downto 0);
    signal mem_owner    : std_logic_vector(1 downto 0);
    -- akcelerator
    signal accel_start, accel_busy, accel_done : std_logic;
    signal accel_cycles : std_logic_vector(31 downto 0);
    signal accel_rd_en, accel_wr_en : std_logic;
    signal accel_rd_addr, accel_wr_addr : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal accel_ax, accel_ay : std_logic_vector(C_A_BW-1 downto 0);
    -- integrator
    signal integ_start, integ_busy, integ_done : std_logic;
    signal integ_pass   : std_logic_vector(1 downto 0);
    signal integ_rd_en  : std_logic;
    signal integ_rd_addr, integ_wr_addr : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal integ_wr_pos_en, integ_wr_vel_en, integ_wr_mass_zero_en : std_logic;
    signal integ_x, integ_y   : std_logic_vector(C_POS_BW-1 downto 0);
    signal integ_vx, integ_vy : std_logic_vector(C_V_BW-1 downto 0);
    -- port B memorija, po grupama sa zajednickom adresom
    signal read_en : std_logic;
    signal pos_en, pos_we, mass_en, mass_we, acc_en, acc_we, vel_en, vel_we : std_logic;
    signal pos_addr, mass_addr, acc_addr, vel_addr : std_logic_vector(G_ADDR_BW-1 downto 0);
    -- izlazni registri memorija (drugi takt kasnjenja citanja)
    signal x_q, y_q   : std_logic_vector(C_POS_BW-1 downto 0) := (others => '0');
    signal m_q        : std_logic_vector(C_M_BW-1 downto 0) := (others => '0');
    signal ax_q, ay_q : std_logic_vector(C_A_BW-1 downto 0) := (others => '0');
    signal vx_q, vy_q : std_logic_vector(C_V_BW-1 downto 0) := (others => '0');

    -- adresa reci -> bajtovska adresa (pomeraj za dva mesta ulevo)
    function byte_address(word_addr : std_logic_vector) return std_logic_vector is
    begin
        return std_logic_vector(shift_left(resize(unsigned(word_addr), 32), 2));
    end function;
begin
    reset <= not resetn;

    sim_controller : entity work.nbody_sim_controller
        generic map (G_ADDR_BW => G_ADDR_BW, G_COMBINED_PASS => G_COMBINED_PASS)
        port map (
            clk => clk, reset => reset,
            start    => gpio_ctrl(0),
            mode     => gpio_ctrl(1),
            k_steps  => gpio_ctrl(16+C_K_STEPS_BW-1 downto 16),
            n_bodies => gpio_n(G_ADDR_BW downto 0),
            eps2     => gpio_eps2(C_R2_BW-1 downto 0),
            busy => busy, done => done, cycles => cycles,
            n_latched => n_latched, eps2_latched => eps2_latched,
            accel_start => accel_start, accel_busy => accel_busy, accel_done => accel_done,
            accel_cycles => accel_cycles,
            integ_start => integ_start, integ_pass => integ_pass, integ_busy => integ_busy,
            integ_done => integ_done,
            mem_owner => mem_owner);

    accel : entity work.nbody_accel
        generic map (G_ADDR_BW => G_ADDR_BW, G_P => G_P, G_SYSTOLIC => G_SYSTOLIC)
        port map (
            clk => clk, reset => reset,
            start => accel_start, n_bodies => n_latched, eps2 => eps2_latched,
            busy => accel_busy, done => accel_done, cycles => accel_cycles,
            rd_en => accel_rd_en, rd_addr => accel_rd_addr,
            x_in => x_q, y_in => y_q, m_in => m_q,
            wr_en => accel_wr_en, wr_addr => accel_wr_addr,
            ax_out => accel_ax, ay_out => accel_ay);

    integrator : entity work.nbody_integrator
        generic map (G_ADDR_BW => G_ADDR_BW, G_BLOCK_SIZE => G_BLOCK_SIZE)
        port map (
            clk => clk, reset => reset,
            start => integ_start, pass_mode => integ_pass, n_bodies => n_latched,
            busy => integ_busy, done => integ_done,
            rd_en => integ_rd_en, rd_addr => integ_rd_addr,
            x_in => x_q, y_in => y_q, vx_in => vx_q, vy_in => vy_q, ax_in => ax_q, ay_in => ay_q,
            wr_addr => integ_wr_addr, x_out => integ_x, y_out => integ_y,
            vx_out => integ_vx, vy_out => integ_vy,
            wr_pos_en => integ_wr_pos_en, wr_vel_en => integ_wr_vel_en,
            wr_mass_zero_en => integ_wr_mass_zero_en);

    memory_manager : entity work.nbody_memory_manager
        generic map (G_ADDR_BW => G_ADDR_BW)
        port map (
            mem_owner => mem_owner,
            accel_rd_en => accel_rd_en, accel_rd_addr => accel_rd_addr,
            accel_wr_en => accel_wr_en, accel_wr_addr => accel_wr_addr,
            accel_ax => accel_ax, accel_ay => accel_ay,
            integ_rd_en => integ_rd_en, integ_rd_addr => integ_rd_addr,
            integ_wr_addr => integ_wr_addr, integ_wr_pos_en => integ_wr_pos_en,
            integ_wr_vel_en => integ_wr_vel_en, integ_wr_mass_zero_en => integ_wr_mass_zero_en,
            integ_x => integ_x, integ_y => integ_y, integ_vx => integ_vx, integ_vy => integ_vy,
            read_en => read_en,
            pos_en => pos_en, pos_we => pos_we, pos_addr => pos_addr,
            x_din => bram_x_din, y_din => bram_y_din,
            mass_en => mass_en, mass_we => mass_we, mass_addr => mass_addr,
            m_din => bram_m_din,
            acc_en => acc_en, acc_we => acc_we, acc_addr => acc_addr,
            ax_din => bram_ax_din, ay_din => bram_ay_din,
            vel_en => vel_en, vel_we => vel_we, vel_addr => vel_addr,
            vx_din => bram_vx_din, vy_din => bram_vy_din);

    -- izlazni registri memorija: rade samo dok je read_en = '1'
    process(clk)
    begin
        if rising_edge(clk) then
            if read_en = '1' then
                x_q  <= bram_x_dout(C_POS_BW-1 downto 0);
                y_q  <= bram_y_dout(C_POS_BW-1 downto 0);
                m_q  <= bram_m_dout(C_M_BW-1 downto 0);
                ax_q <= bram_ax_dout(C_A_BW-1 downto 0);
                ay_q <= bram_ay_dout(C_A_BW-1 downto 0);
                vx_q <= bram_vx_dout(C_V_BW-1 downto 0);
                vy_q <= bram_vy_dout(C_V_BW-1 downto 0);
            end if;
        end if;
    end process;

    gpio_status <= (0 => done, 1 => busy, others => '0');
    gpio_cycles <= cycles;

    -- port B svih memorija
    bram_x_clk  <= clk;  bram_x_rst  <= '0';  bram_x_en  <= pos_en;
    bram_x_we   <= (others => pos_we);   bram_x_addr  <= byte_address(pos_addr);
    bram_y_clk  <= clk;  bram_y_rst  <= '0';  bram_y_en  <= pos_en;
    bram_y_we   <= (others => pos_we);   bram_y_addr  <= byte_address(pos_addr);
    bram_m_clk  <= clk;  bram_m_rst  <= '0';  bram_m_en  <= mass_en;
    bram_m_we   <= (others => mass_we);  bram_m_addr  <= byte_address(mass_addr);
    bram_ax_clk <= clk;  bram_ax_rst <= '0';  bram_ax_en <= acc_en;
    bram_ax_we  <= (others => acc_we);   bram_ax_addr <= byte_address(acc_addr);
    bram_ay_clk <= clk;  bram_ay_rst <= '0';  bram_ay_en <= acc_en;
    bram_ay_we  <= (others => acc_we);   bram_ay_addr <= byte_address(acc_addr);
    bram_vx_clk <= clk;  bram_vx_rst <= '0';  bram_vx_en <= vel_en;
    bram_vx_we  <= (others => vel_we);   bram_vx_addr <= byte_address(vel_addr);
    bram_vy_clk <= clk;  bram_vy_rst <= '0';  bram_vy_en <= vel_en;
    bram_vy_we  <= (others => vel_we);   bram_vy_addr <= byte_address(vel_addr);
end Structural;
