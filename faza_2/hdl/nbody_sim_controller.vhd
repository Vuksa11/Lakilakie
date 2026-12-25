----------------------------------------------------------------------------------
-- nbody_sim_controller: glavna masina stanja, iznad akceleratora i integratora.
--
--   mode = '0' : samo ubrzanja, isto kao osnovna verzija
--   mode = '1' : ubrzanja za zatecene polozaje, pa k_steps vremenskih koraka
--
--   IDLE --start--> ACCEL_INITIAL --mode 0--> DONE
--                        | mode 1
--                        v
--                  +--> KICK1 --> DRIFT --> ACCEL_NEW --> KICK2 --+--> DONE
--                  +---------------- ima jos koraka --------------+
--
-- Svako od ovih stanja je jedan poziv podredjenog modula, u tri faze:
--   CALL_START     : impuls start
--   CALL_WAIT_BUSY : ceka se busy = '1', jer je done jos '1' od prethodnog poziva
--   CALL_WAIT_DONE : ceka se done = '1', a to je tek posle poslednjeg upisa
-- Novi prolaz zato nikad ne pocinje dok prethodni nije zavrsen za sva tela.
--
-- G_COMBINED_PASS = true spaja KICK1 i DRIFT u jedan prolaz kroz memoriju. Rezultat je
-- isti, a ustedi se jedan prolaz po koraku.
--
-- cycles: za mode = '0' broj taktova akceleratora, isto kao u osnovnoj verziji; za
-- mode = '1' trajanje celog poziva. Taj brojac se zaustavlja na najvecoj vrednosti, jer
-- najduzi pozivi (N = 1024, k_steps = 65535, jedan lanac) ne staju u 32 bita.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_integ_pkg.all;

entity nbody_sim_controller is
    generic (
        G_ADDR_BW       : natural := 10;
        G_COMBINED_PASS : boolean := false
    );
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        -- komande i status prema procesoru
        start        : in  std_logic;           -- rastuca ivica
        mode         : in  std_logic;
        k_steps      : in  std_logic_vector(C_K_STEPS_BW-1 downto 0);
        n_bodies     : in  std_logic_vector(G_ADDR_BW downto 0);
        eps2         : in  std_logic_vector(C_R2_BW-1 downto 0);
        busy         : out std_logic;
        done         : out std_logic;
        cycles       : out std_logic_vector(31 downto 0);
        -- parametri zakljucani za ceo poziv
        n_latched    : out std_logic_vector(G_ADDR_BW downto 0);
        eps2_latched : out std_logic_vector(C_R2_BW-1 downto 0);
        -- nbody_accel
        accel_start  : out std_logic;
        accel_busy   : in  std_logic;
        accel_done   : in  std_logic;
        accel_cycles : in  std_logic_vector(31 downto 0);
        -- nbody_integrator
        integ_start  : out std_logic;
        integ_pass   : out std_logic_vector(1 downto 0);
        integ_busy   : in  std_logic;
        integ_done   : in  std_logic;
        -- ko trenutno koristi port B memorija
        mem_owner    : out std_logic_vector(1 downto 0)
    );
end nbody_sim_controller;

architecture Behavioral of nbody_sim_controller is
    type t_state is (ST_IDLE, ST_ACCEL_INITIAL, ST_KICK1, ST_DRIFT, ST_ACCEL_NEW, ST_KICK2,
                     ST_DONE);
    type t_call is (CALL_START, CALL_WAIT_BUSY, CALL_WAIT_DONE);
    signal state : t_state;
    signal call  : t_call;

    signal start_d      : std_logic;
    signal running      : std_logic;
    signal use_accel    : std_logic;                    -- stanje poziva akcelerator
    signal use_integ    : std_logic;                    -- stanje poziva integrator
    signal called_busy  : std_logic;                    -- status pozvanog modula
    signal called_done  : std_logic;
    signal call_ended   : std_logic;

    signal mode_r       : std_logic;
    signal steps_left_r : unsigned(C_K_STEPS_BW-1 downto 0);
    signal n_r          : std_logic_vector(G_ADDR_BW downto 0);
    signal eps2_r       : std_logic_vector(C_R2_BW-1 downto 0);
    signal cycles_r     : unsigned(31 downto 0);

    constant C_CYCLES_MAX : unsigned(31 downto 0) := (others => '1');
begin

    running     <= '0' when state = ST_IDLE or state = ST_DONE else '1';
    use_accel   <= '1' when state = ST_ACCEL_INITIAL or state = ST_ACCEL_NEW else '0';
    use_integ   <= running and not use_accel;

    called_busy <= accel_busy when use_accel = '1' else integ_busy;
    called_done <= accel_done when use_accel = '1' else integ_done;
    call_ended  <= '1' when running = '1' and call = CALL_WAIT_DONE and called_done = '1' else '0';

    process(clk)
    begin
        if rising_edge(clk) then
            start_d <= start;

            if reset = '1' then
                state        <= ST_IDLE;
                call         <= CALL_START;
                mode_r       <= '0';
                steps_left_r <= (others => '0');
                n_r          <= (others => '0');
                eps2_r       <= (others => '0');
                cycles_r     <= (others => '0');
            else
                if running = '1' and cycles_r /= C_CYCLES_MAX then
                    cycles_r <= cycles_r + 1;
                end if;

                -- tok jednog poziva, isti u svim stanjima
                if running = '1' then
                    case call is
                        when CALL_START =>
                            call <= CALL_WAIT_BUSY;
                        when CALL_WAIT_BUSY =>
                            if called_busy = '1' then
                                call <= CALL_WAIT_DONE;
                            end if;
                        when CALL_WAIT_DONE =>
                            if called_done = '1' then
                                call <= CALL_START;
                            end if;
                    end case;
                end if;

                -- redosled poziva
                case state is

                    when ST_IDLE | ST_DONE =>
                        if start = '1' and start_d = '0' then
                            mode_r       <= mode;
                            steps_left_r <= unsigned(k_steps);
                            n_r          <= n_bodies;
                            eps2_r       <= eps2;
                            cycles_r     <= (others => '0');
                            call         <= CALL_START;
                            state        <= ST_ACCEL_INITIAL;
                        end if;

                    when ST_ACCEL_INITIAL =>
                        if call_ended = '1' then
                            if mode_r = '0' or steps_left_r = 0 then
                                state <= ST_DONE;
                            else
                                state <= ST_KICK1;
                            end if;
                        end if;

                    when ST_KICK1 =>
                        if call_ended = '1' then
                            if G_COMBINED_PASS then
                                state <= ST_ACCEL_NEW;      -- DRIFT je uradjen u istom prolazu
                            else
                                state <= ST_DRIFT;
                            end if;
                        end if;

                    when ST_DRIFT =>
                        if call_ended = '1' then
                            state <= ST_ACCEL_NEW;
                        end if;

                    when ST_ACCEL_NEW =>
                        if call_ended = '1' then
                            state <= ST_KICK2;
                        end if;

                    when ST_KICK2 =>
                        if call_ended = '1' then
                            steps_left_r <= steps_left_r - 1;
                            if steps_left_r = 1 then
                                state <= ST_DONE;
                            else
                                state <= ST_KICK1;
                            end if;
                        end if;

                end case;
            end if;
        end if;
    end process;

    accel_start <= '1' when use_accel = '1' and call = CALL_START else '0';
    integ_start <= '1' when use_integ = '1' and call = CALL_START else '0';

    integ_pass  <= C_PASS_DRIFT      when state = ST_DRIFT else
                   C_PASS_KICK_DRIFT when state = ST_KICK1 and G_COMBINED_PASS else
                   C_PASS_KICK;

    mem_owner   <= C_OWNER_ACCEL when use_accel = '1' else
                   C_OWNER_INTEG when use_integ = '1' else
                   C_OWNER_NONE;

    n_latched    <= n_r;
    eps2_latched <= eps2_r;
    busy         <= running;
    done         <= '1' when state = ST_DONE else '0';
    cycles       <= accel_cycles when mode_r = '0' else std_logic_vector(cycles_r);

end Behavioral;
