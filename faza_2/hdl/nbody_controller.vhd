----------------------------------------------------------------------------------
-- nbody_controller: masina stanja akceleratora i generator adresa.
--
--   IDLE --start--> INIT --> LOAD --> STREAM --> DRAIN --> DONE --start--> INIT ...
--
--   INIT  : priprema granica iz zakljucanog broja tela
--   LOAD  : cita prvih min(P, N) tela, to su ciljevi (tela i) prve runde
--   STREAM: za i_base = 0, P, 2P, ... cita sva tela j = 0 .. N-1, po jedno u svakom
--           taktu i bez pauze izmedju rundi
--   DRAIN : nema novih zahteva; ceka se da svih N rezultata bude upisano
--   DONE  : done = '1' do sledeceg starta
--
-- Uz svaku adresu izlaze i oznake zahteva: request_valid (zahtev je stvaran),
-- load_target (punjenje ciljeva), round_base (i_base), round_first i round_last.
-- Ciljevi ostalih rundi ne citaju se posebno: nbody_input_manager ih hvata dok u
-- prethodnoj rundi ionako prolaze kao tela j.
--
-- start deluje na rastucu ivicu i ne uzima se u obzir dok je busy = '1'. Tada se
-- zakljucavaju n_bodies i eps2, pa kasnija promena ulaza ne utice na obradu.
-- cycles je broj taktova od prihvatanja starta do upisa poslednjeg rezultata.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;

entity nbody_controller is
    generic (
        G_ADDR_BW : natural  := 10;
        G_P       : positive := 1           -- broj procesnih lanaca
    );
    port (
        clk           : in  std_logic;
        reset         : in  std_logic;
        start         : in  std_logic;
        n_bodies      : in  std_logic_vector(G_ADDR_BW downto 0);    -- 1 .. 2^G_ADDR_BW
        eps2          : in  std_logic_vector(C_R2_BW-1 downto 0);
        write_commit  : in  std_logic;      -- jedan rezultat se upisuje u memoriju
        -- parametri zakljucani na pocetku obrade
        n_latched     : out std_logic_vector(G_ADDR_BW downto 0);
        eps2_latched  : out std_logic_vector(C_R2_BW-1 downto 0);
        -- zahtev za citanje i njegove oznake
        rd_en         : out std_logic;
        rd_addr       : out std_logic_vector(G_ADDR_BW-1 downto 0);
        request_valid : out std_logic;
        load_target   : out std_logic;
        round_base    : out std_logic_vector(G_ADDR_BW-1 downto 0);
        round_first   : out std_logic;
        round_last    : out std_logic;
        -- status
        busy          : out std_logic;
        done          : out std_logic;
        cycles        : out std_logic_vector(31 downto 0)
    );
end nbody_controller;

architecture Behavioral of nbody_controller is
    type t_state is (ST_IDLE, ST_INIT, ST_LOAD, ST_STREAM, ST_DRAIN, ST_DONE);
    signal state : t_state;

    signal start_d     : std_logic;                             -- start iz prethodnog takta
    signal running     : std_logic;                             -- obrada je u toku

    signal n_r         : unsigned(G_ADDR_BW downto 0);          -- N
    signal eps2_r      : std_logic_vector(C_R2_BW-1 downto 0);
    signal last_body_r : unsigned(G_ADDR_BW-1 downto 0);        -- N - 1
    signal last_load_r : unsigned(G_ADDR_BW-1 downto 0);        -- min(P, N) - 1

    signal j_r         : unsigned(G_ADDR_BW-1 downto 0);        -- telo koje se cita
    signal base_r      : unsigned(G_ADDR_BW-1 downto 0);        -- i_base
    -- i_base + P moze da predje opseg adrese, pa se racuna sa dva bita vise
    signal next_base   : unsigned(G_ADDR_BW+1 downto 0);

    signal writes_r    : unsigned(G_ADDR_BW downto 0);          -- broj upisanih rezultata
    signal cycles_r    : unsigned(31 downto 0);
begin

    assert G_P <= 2**G_ADDR_BW
        report "nbody_controller: G_P ne sme biti veci od najveceg broja tela" severity failure;

    next_base <= resize(base_r, G_ADDR_BW+2) + G_P;

    running <= '0' when state = ST_IDLE or state = ST_DONE else '1';

    process(clk)
    begin
        if rising_edge(clk) then
            start_d <= start;       -- prati ulaz i tokom reseta, da reset ne napravi laznu ivicu

            if reset = '1' then
                state         <= ST_IDLE;
                n_r           <= (others => '0');
                eps2_r        <= (others => '0');
                last_body_r   <= (others => '0');
                last_load_r   <= (others => '0');
                j_r           <= (others => '0');
                base_r        <= (others => '0');
                writes_r      <= (others => '0');
                cycles_r      <= (others => '0');
                rd_addr       <= (others => '0');
                round_base    <= (others => '0');
                request_valid <= '0';
                load_target   <= '0';
                round_first   <= '0';
                round_last    <= '0';
            else
                -- ako stanje ispod ne zada drugacije, u ovom taktu nema novog zahteva
                request_valid <= '0';
                load_target   <= '0';
                round_first   <= '0';
                round_last    <= '0';

                if running = '1' then
                    cycles_r <= cycles_r + 1;
                    if write_commit = '1' then
                        writes_r <= writes_r + 1;
                    end if;
                end if;

                case state is

                    when ST_IDLE | ST_DONE =>
                        if start = '1' and start_d = '0' then
                            n_r      <= unsigned(n_bodies);
                            eps2_r   <= eps2;
                            j_r      <= (others => '0');
                            base_r   <= (others => '0');
                            writes_r <= (others => '0');
                            cycles_r <= (others => '0');
                            state    <= ST_INIT;
                        end if;

                    when ST_INIT =>
                        last_body_r <= resize(n_r - 1, G_ADDR_BW);
                        if n_r < G_P then
                            last_load_r <= resize(n_r - 1, G_ADDR_BW);
                        else
                            last_load_r <= to_unsigned(G_P - 1, G_ADDR_BW);
                        end if;

                        if n_r = 0 then
                            state <= ST_DONE;           -- nema tela, nema posla
                        else
                            state <= ST_LOAD;
                        end if;

                    when ST_LOAD =>
                        request_valid <= '1';
                        load_target   <= '1';
                        rd_addr       <= std_logic_vector(j_r);
                        round_base    <= std_logic_vector(base_r);
                        if j_r = last_load_r then
                            j_r   <= (others => '0');
                            state <= ST_STREAM;
                        else
                            j_r <= j_r + 1;
                        end if;

                    when ST_STREAM =>
                        request_valid <= '1';
                        rd_addr       <= std_logic_vector(j_r);
                        round_base    <= std_logic_vector(base_r);
                        if j_r = 0 then
                            round_first <= '1';
                        end if;
                        if j_r = last_body_r then       -- kraj runde
                            round_last <= '1';
                            j_r        <= (others => '0');
                            if next_base >= n_r then
                                state <= ST_DRAIN;      -- to je bila poslednja runda
                            else
                                base_r <= resize(next_base, G_ADDR_BW);
                            end if;
                        else
                            j_r <= j_r + 1;
                        end if;

                    when ST_DRAIN =>
                        -- ovaj upis je N-ti
                        if write_commit = '1' and writes_r = last_body_r then
                            state <= ST_DONE;
                        end if;

                end case;
            end if;
        end if;
    end process;

    -- Dozvola citanja je stalno aktivna dok traje obrada (preporuka iz odeljka 4.5):
    -- time je sigurno '1' u oba takta svakog citanja, ukljucujuci i poslednje.
    rd_en        <= running;

    n_latched    <= std_logic_vector(n_r);
    eps2_latched <= eps2_r;
    busy         <= running;
    done         <= '1' when state = ST_DONE else '0';
    cycles       <= std_logic_vector(cycles_r);

end Behavioral;
