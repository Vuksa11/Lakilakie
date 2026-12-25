----------------------------------------------------------------------------------
-- nbody_accel: akcelerator za racunanje ubrzanja u sistemu N tela.
--
-- Portovi su isti kao u zadatom interfejsu iz faze 1 (koriste ih testbench nbody_tb.vhd i
-- omotac nbody_bd_wrapper.vhd). Za nadogradnju iz odeljka 6.1 dodata su samo dva generika,
-- G_P i G_SYSTOLIC. Sa podrazumevanim vrednostima akcelerator radi isto kao u fazi 1.
--
-- Formati su zadati konstantama u paketu nbody_pkg (tekst zadatka, odeljak 4.3):
--   x_in, y_in     : Q2.16 sa znakom  (C_POS_BW = 18 bita)
--   m_in           : Q0.24 bez znaka  (C_M_BW = 24 bita), G je vec uracunato u masu
--   eps2           : Q6.24 bez znaka  (C_R2_BW = 30 bita)
--   ax_out, ay_out : Q12.20 sa znakom (C_A_BW = 32 bita)
-- U arhitekturi ne sme biti brojeva koji zavise od formata, vec samo konstante iz paketa.
--
-- Memorije x, y i m citaju se istom adresom rd_addr; podatak je dostupan na
-- x_in, y_in i m_in dva takta posle postavljanja adrese (memorije imaju izlazni
-- registar, HIGH_PERFORMANCE), a rd_en mora biti '1' u oba takta.
-- Rezultat za telo i upisuje se postavljanjem wr_en = '1' u trajanju jednog
-- takta, uz wr_addr = i i vrednosti na ax_out i ay_out.
--
-- ARHITEKTURA samo povezuje module, svaki je u svom fajlu:
--
--   nbody_controller --> nbody_read_delay --> nbody_distributor
--          ^                                        |
--          |                      +-----------------+-----------------+
--          |                      v                                   v
--          |            nbody_input_manager 0   ...   nbody_input_manager P-1
--          |                      v                                   v
--          |                 nbody_lane 0       ...          nbody_lane P-1
--          |                      +-----------------+-----------------+
--          |                                        v
--          +------- write_commit ------ nbody_output_manager --> ax, ay
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;

entity nbody_accel is
    generic (
        G_ADDR_BW  : natural  := 10;       -- najveci broj tela je 2^G_ADDR_BW
        -- nadogradnja iz odeljka 6.1
        G_P        : positive := 1;        -- broj paralelnih procesnih lanaca
        G_SYSTOLIC : boolean  := false     -- false: razvodjenje, true: sistolicki prenos
    );
    port (
        clk      : in  std_logic;
        reset    : in  std_logic;          -- sinhroni reset, aktivan na '1'
        -- upravljanje i status
        start    : in  std_logic;          -- obrada pocinje na rastucu ivicu
        n_bodies : in  std_logic_vector(G_ADDR_BW downto 0);  -- broj tela, 1 .. 2^G_ADDR_BW
        eps2     : in  std_logic_vector(C_R2_BW-1 downto 0);  -- eps^2
        busy     : out std_logic;          -- '1' dok traje obrada
        done     : out std_logic;          -- '1' od zavrsetka obrade do sledeceg starta
        cycles   : out std_logic_vector(31 downto 0);         -- broj taktova poslednje obrade
        -- citanje ulaznih memorija (kasnjenje dva takta, rd_en aktivan u oba)
        rd_en    : out std_logic;
        rd_addr  : out std_logic_vector(G_ADDR_BW-1 downto 0);
        x_in     : in  std_logic_vector(C_POS_BW-1 downto 0);
        y_in     : in  std_logic_vector(C_POS_BW-1 downto 0);
        m_in     : in  std_logic_vector(C_M_BW-1 downto 0);
        -- upis rezultata
        wr_en    : out std_logic;
        wr_addr  : out std_logic_vector(G_ADDR_BW-1 downto 0);
        ax_out   : out std_logic_vector(C_A_BW-1 downto 0);
        ay_out   : out std_logic_vector(C_A_BW-1 downto 0)
    );
end nbody_accel;

architecture Behavioral of nbody_accel is
    -- parametri zakljucani na pocetku obrade
    signal n_latched     : std_logic_vector(G_ADDR_BW downto 0);
    signal eps2_latched  : std_logic_vector(C_R2_BW-1 downto 0);
    -- zahtev za citanje i njegove oznake
    signal request_addr  : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal request_valid : std_logic;
    signal request_load  : std_logic;
    signal request_base  : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal request_first : std_logic;
    signal request_last  : std_logic;
    -- iste oznake, poravnate sa podacima iz memorije
    signal body_index    : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal body_valid    : std_logic;
    signal body_load     : std_logic;
    signal body_base     : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal body_first    : std_logic;
    signal body_last     : std_logic;
    -- telo j na ulazu svakog lanca
    signal lane_x        : std_logic_vector(G_P*C_POS_BW-1 downto 0);
    signal lane_y        : std_logic_vector(G_P*C_POS_BW-1 downto 0);
    signal lane_m        : std_logic_vector(G_P*C_M_BW-1 downto 0);
    signal lane_index    : std_logic_vector(G_P*G_ADDR_BW-1 downto 0);
    signal lane_base     : std_logic_vector(G_P*G_ADDR_BW-1 downto 0);
    signal lane_valid    : std_logic_vector(G_P-1 downto 0);
    signal lane_load     : std_logic_vector(G_P-1 downto 0);
    signal lane_first    : std_logic_vector(G_P-1 downto 0);
    signal lane_last     : std_logic_vector(G_P-1 downto 0);
    -- rezultati lanaca
    signal result_ax     : std_logic_vector(G_P*C_A_BW-1 downto 0);
    signal result_ay     : std_logic_vector(G_P*C_A_BW-1 downto 0);
    signal result_index  : std_logic_vector(G_P*G_ADDR_BW-1 downto 0);
    signal result_valid  : std_logic_vector(G_P-1 downto 0);
    signal write_commit  : std_logic;
begin

    controller : entity work.nbody_controller
        generic map (G_ADDR_BW => G_ADDR_BW, G_P => G_P)
        port map (
            clk => clk, reset => reset, start => start, n_bodies => n_bodies, eps2 => eps2,
            write_commit => write_commit,
            n_latched => n_latched, eps2_latched => eps2_latched,
            rd_en => rd_en, rd_addr => request_addr,
            request_valid => request_valid, load_target => request_load,
            round_base => request_base, round_first => request_first, round_last => request_last,
            busy => busy, done => done, cycles => cycles);

    rd_addr <= request_addr;

    read_delay : entity work.nbody_read_delay
        generic map (G_ADDR_BW => G_ADDR_BW, G_MEM_LATENCY => C_MEM_LATENCY)
        port map (
            clk => clk, reset => reset,
            rd_addr => request_addr, request_valid => request_valid,
            load_target_in => request_load, round_base_in => request_base,
            round_first_in => request_first, round_last_in => request_last,
            body_index => body_index, body_valid => body_valid,
            load_target_out => body_load, round_base_out => body_base,
            round_first_out => body_first, round_last_out => body_last);

    distributor : entity work.nbody_distributor
        generic map (G_ADDR_BW => G_ADDR_BW, G_P => G_P, G_SYSTOLIC => G_SYSTOLIC)
        port map (
            clk => clk, reset => reset,
            body_x => x_in, body_y => y_in, body_m => m_in, body_index => body_index,
            round_base => body_base, body_valid => body_valid, load_target => body_load,
            round_first => body_first, round_last => body_last,
            lane_x => lane_x, lane_y => lane_y, lane_m => lane_m, lane_index => lane_index,
            lane_base => lane_base, lane_valid => lane_valid, lane_load => lane_load,
            lane_first => lane_first, lane_last => lane_last);

    lanes : for p in 0 to G_P-1 generate
        signal xi, yi, xj, yj : signed(C_POS_BW-1 downto 0);
        signal mj             : unsigned(C_M_BW-1 downto 0);
        signal pair_valid     : std_logic;
        signal pair_first     : std_logic;
        signal pair_last      : std_logic;
        signal target_index   : std_logic_vector(G_ADDR_BW-1 downto 0);
        signal ax, ay         : signed(C_A_BW-1 downto 0);
    begin
        input_manager : entity work.nbody_input_manager
            generic map (G_ADDR_BW => G_ADDR_BW, G_P => G_P, G_LANE_ID => p)
            port map (
                clk => clk, reset => reset, n_bodies => n_latched,
                body_x      => lane_x((p+1)*C_POS_BW-1 downto p*C_POS_BW),
                body_y      => lane_y((p+1)*C_POS_BW-1 downto p*C_POS_BW),
                body_m      => lane_m((p+1)*C_M_BW-1 downto p*C_M_BW),
                body_index  => lane_index((p+1)*G_ADDR_BW-1 downto p*G_ADDR_BW),
                round_base  => lane_base((p+1)*G_ADDR_BW-1 downto p*G_ADDR_BW),
                body_valid  => lane_valid(p),
                load_target => lane_load(p),
                round_first => lane_first(p),
                round_last  => lane_last(p),
                xi => xi, yi => yi, xj => xj, yj => yj, mj => mj,
                pair_valid => pair_valid, pair_first => pair_first, pair_last => pair_last,
                target_index => target_index);

        lane : entity work.nbody_lane
            generic map (G_ADDR_BW => G_ADDR_BW)
            port map (
                clk => clk, reset => reset,
                xi => xi, yi => yi, xj => xj, yj => yj, mj => mj, eps2 => unsigned(eps2_latched),
                pair_valid => pair_valid, pair_first => pair_first, pair_last => pair_last,
                target_index => target_index,
                ax => ax, ay => ay,
                result_index => result_index((p+1)*G_ADDR_BW-1 downto p*G_ADDR_BW),
                result_valid => result_valid(p));

        result_ax((p+1)*C_A_BW-1 downto p*C_A_BW) <= std_logic_vector(ax);
        result_ay((p+1)*C_A_BW-1 downto p*C_A_BW) <= std_logic_vector(ay);
    end generate;

    output_manager : entity work.nbody_output_manager
        generic map (G_ADDR_BW => G_ADDR_BW, G_P => G_P)
        port map (
            clk => clk, reset => reset,
            lane_ax => result_ax, lane_ay => result_ay, lane_index => result_index,
            lane_valid => result_valid,
            wr_en => wr_en, wr_addr => wr_addr, ax_out => ax_out, ay_out => ay_out,
            write_commit => write_commit);

end Behavioral;
