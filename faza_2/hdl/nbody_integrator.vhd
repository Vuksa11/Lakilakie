----------------------------------------------------------------------------------
-- nbody_integrator: jedan prolaz integracije kroz sva tela (odeljak 6.2 zadatka).
--
-- pass_mode bira sta se racuna (konstante C_PASS_* iz paketa nbody_integ_pkg):
--   KICK       : V = V + A*dt/2         cita V i A,     upisuje V
--   DRIFT      : X = X + V*dt           cita X i V,     upisuje X, po potrebi i masu 0
--   KICK_DRIFT : oba u jednom prolazu   cita X, V i A,  upisuje X i V, po potrebi i masu 0
--
-- Tela se obradjuju u blokovima od G_BLOCK_SIZE, jer se ista memorija i cita i upisuje
-- kroz isti port B:
--
--   memorije --> kick_drift_pipeline (x, y) --> nbody_block_buffer --> memorije
--
--   IDLE --start--> NEXT_BLOCK --> READ_BLOCK --> DRAIN_READ --> FLUSH --> LAST_WRITE --> DONE
--                       ^                                          |
--                       +-------------- ima jos tela --------------+
--
--   NEXT_BLOCK : odredi kraj bloka, najvise do N
--   READ_BLOCK : cita po jedno telo u taktu; racun tece uporedo sa citanjem
--   DRAIN_READ : ceka da poslednji podatak izadje iz memorije
--   FLUSH      : upisuje rezultate, po jedan u taktu
--   LAST_WRITE : poslednji upis je na portu memorije
--
-- Prolaz zato traje oko 2N taktova, a ne N: svako telo trosi jedan takt porta za citanje
-- i jedan za upis. start deluje na rastucu ivicu i ne uzima se u obzir dok je busy = '1'.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;
use work.nbody_integ_pkg.all;

entity nbody_integrator is
    generic (
        G_ADDR_BW    : natural  := 10;
        G_BLOCK_SIZE : positive := 16
    );
    port (
        clk             : in  std_logic;
        reset           : in  std_logic;
        start           : in  std_logic;
        pass_mode       : in  std_logic_vector(1 downto 0);
        n_bodies        : in  std_logic_vector(G_ADDR_BW downto 0);
        busy            : out std_logic;
        done            : out std_logic;        -- '1' do sledeceg starta
        -- citanje (podatak stize C_MEM_LATENCY taktova posle adrese)
        rd_en           : out std_logic;
        rd_addr         : out std_logic_vector(G_ADDR_BW-1 downto 0);
        x_in, y_in      : in  std_logic_vector(C_POS_BW-1 downto 0);
        vx_in, vy_in    : in  std_logic_vector(C_V_BW-1 downto 0);
        ax_in, ay_in    : in  std_logic_vector(C_A_BW-1 downto 0);
        -- upis
        wr_addr         : out std_logic_vector(G_ADDR_BW-1 downto 0);
        x_out, y_out    : out std_logic_vector(C_POS_BW-1 downto 0);
        vx_out, vy_out  : out std_logic_vector(C_V_BW-1 downto 0);
        wr_pos_en       : out std_logic;        -- upis u x i y
        wr_vel_en       : out std_logic;        -- upis u vx i vy
        wr_mass_zero_en : out std_logic         -- upis nule u m
    );
end nbody_integrator;

architecture Behavioral of nbody_integrator is
    type t_state is (ST_IDLE, ST_NEXT_BLOCK, ST_READ_BLOCK, ST_DRAIN_READ, ST_FLUSH,
                     ST_LAST_WRITE, ST_DONE);
    signal state : t_state;

    signal start_d       : std_logic;
    signal do_kick       : std_logic;
    signal do_drift      : std_logic;
    signal n_r           : unsigned(G_ADDR_BW downto 0);
    signal read_pos_r    : unsigned(G_ADDR_BW downto 0);    -- sledece telo za citanje
    signal write_pos_r   : unsigned(G_ADDR_BW downto 0);    -- broj tela poslatih na upis
    signal block_end_r   : unsigned(G_ADDR_BW downto 0);    -- prvo telo iza ovog bloka
    signal drain_r       : natural range 0 to C_MEM_LATENCY-1;

    signal request_valid : std_logic;
    signal request_addr  : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal data_valid    : std_logic;                       -- procitano telo je na ulazima
    signal result_valid  : std_logic;
    signal result_index  : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal new_x, new_y   : signed(C_POS_BW-1 downto 0);
    signal new_vx, new_vy : signed(C_V_BW-1 downto 0);
    signal limit_x, limit_y, leaves : std_logic;

    signal buffer_empty  : std_logic;
    signal buffer_read   : std_logic;
    signal write_valid   : std_logic;
    signal write_zero    : std_logic;
    signal write_x, write_y   : signed(C_POS_BW-1 downto 0);
    signal write_vx, write_vy : signed(C_V_BW-1 downto 0);
begin

    ------------------------------------------------------------------ masina stanja
    process(clk)
    begin
        if rising_edge(clk) then
            start_d <= start;

            if reset = '1' then
                state         <= ST_IDLE;
                do_kick       <= '0';
                do_drift      <= '0';
                n_r           <= (others => '0');
                read_pos_r    <= (others => '0');
                write_pos_r   <= (others => '0');
                block_end_r   <= (others => '0');
                drain_r       <= 0;
                rd_en         <= '0';
                request_valid <= '0';
                request_addr  <= (others => '0');
            else
                request_valid <= '0';

                case state is

                    when ST_IDLE | ST_DONE =>
                        if start = '1' and start_d = '0' then
                            do_kick     <= pass_mode(0);
                            do_drift    <= pass_mode(1);
                            n_r         <= unsigned(n_bodies);
                            read_pos_r  <= (others => '0');
                            write_pos_r <= (others => '0');
                            state       <= ST_NEXT_BLOCK;
                        end if;

                    when ST_NEXT_BLOCK =>
                        if n_r - read_pos_r > G_BLOCK_SIZE then
                            block_end_r <= read_pos_r + G_BLOCK_SIZE;
                        else
                            block_end_r <= n_r;             -- poslednji, mozda nepun blok
                        end if;
                        if n_r = 0 then
                            state <= ST_DONE;
                        else
                            state <= ST_READ_BLOCK;
                        end if;

                    when ST_READ_BLOCK =>
                        rd_en         <= '1';
                        request_valid <= '1';
                        request_addr  <= std_logic_vector(resize(read_pos_r, G_ADDR_BW));
                        read_pos_r    <= read_pos_r + 1;
                        if read_pos_r + 1 = block_end_r then
                            drain_r <= 0;
                            state   <= ST_DRAIN_READ;
                        end if;

                    when ST_DRAIN_READ =>
                        -- rd_en ostaje '1' dok i poslednji podatak ne prodje izlazni registar
                        if drain_r = C_MEM_LATENCY-1 then
                            rd_en <= '0';
                            state <= ST_FLUSH;
                        else
                            drain_r <= drain_r + 1;
                        end if;

                    when ST_FLUSH =>
                        if buffer_read = '1' then
                            write_pos_r <= write_pos_r + 1;
                            if write_pos_r + 1 = block_end_r then
                                if block_end_r = n_r then
                                    state <= ST_LAST_WRITE;
                                else
                                    state <= ST_NEXT_BLOCK;
                                end if;
                            end if;
                        end if;

                    when ST_LAST_WRITE =>
                        state <= ST_DONE;

                end case;
            end if;
        end if;
    end process;

    busy        <= '0' when state = ST_IDLE or state = ST_DONE else '1';
    done        <= '1' when state = ST_DONE else '0';
    rd_addr     <= request_addr;
    buffer_read <= '1' when state = ST_FLUSH and buffer_empty = '0' else '0';

    ------------------------------------------------------------------ poravnanje oznaka
    data_valid_delay : entity work.delay_line
        generic map (G_WIDTH => 1, G_DELAY => C_MEM_LATENCY)
        port map (clk => clk, reset => reset, d_in(0) => request_valid, d_out(0) => data_valid);

    index_delay : entity work.delay_line
        generic map (G_WIDTH => G_ADDR_BW, G_DELAY => C_MEM_LATENCY + C_LAT_KICK_DRIFT,
                     G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in => request_addr, d_out => result_index);

    ------------------------------------------------------------------ racun, po jedna osa
    axis_x : entity work.kick_drift_pipeline
        port map (clk => clk, reset => reset, do_kick => do_kick, do_drift => do_drift,
                  pos_in => signed(x_in), vel_in => signed(vx_in), acc_in => signed(ax_in),
                  valid_in => data_valid,
                  pos_out => new_x, vel_out => new_vx, at_limit => limit_x,
                  valid_out => result_valid);

    axis_y : entity work.kick_drift_pipeline
        port map (clk => clk, reset => reset, do_kick => do_kick, do_drift => do_drift,
                  pos_in => signed(y_in), vel_in => signed(vy_in), acc_in => signed(ay_in),
                  valid_in => data_valid,
                  pos_out => new_y, vel_out => new_vy, at_limit => limit_y,
                  valid_out => open);

    leaves <= limit_x or limit_y;       -- dovoljno je da jedna koordinata stigne do granice

    ------------------------------------------------------------------ rezultati cekaju upis
    block_buffer : entity work.nbody_block_buffer
        generic map (G_ADDR_BW => G_ADDR_BW, G_BLOCK_SIZE => G_BLOCK_SIZE)
        port map (clk => clk, reset => reset,
                  wr_en => result_valid, wr_index => result_index,
                  wr_x => new_x, wr_y => new_y, wr_vx => new_vx, wr_vy => new_vy,
                  wr_mass_zero => leaves,
                  rd_en => buffer_read, rd_valid => write_valid, rd_index => wr_addr,
                  rd_x => write_x, rd_y => write_y, rd_vx => write_vx, rd_vy => write_vy,
                  rd_mass_zero => write_zero, empty => buffer_empty);

    x_out           <= std_logic_vector(write_x);
    y_out           <= std_logic_vector(write_y);
    vx_out          <= std_logic_vector(write_vx);
    vy_out          <= std_logic_vector(write_vy);
    wr_pos_en       <= write_valid and do_drift;
    wr_vel_en       <= write_valid and do_kick;
    wr_mass_zero_en <= write_valid and write_zero;

end Behavioral;
