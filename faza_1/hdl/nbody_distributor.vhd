----------------------------------------------------------------------------------
-- nbody_distributor: dovodi telo j iz memorije do svih P procesnih lanaca.
--
--   G_SYSTOLIC = false, razvodjenje (engl. broadcast): jedan registar R0 pokrece ulaze
--   svih lanaca, pa svi dobijaju isto telo u istom taktu.
--
--        memorija --> R0 --+--> lanac 0
--                          +--> lanac 1
--                          +--> lanac P-1
--
--   G_SYSTOLIC = true, sistolicki prenos: svaki lanac ima svoj registar, a registri su
--   vezani u niz. Lanac p dobija isti niz tela kao lanac 0, samo p taktova kasnije.
--
--        memorija --> R0 --> R1 --> ... --> R(P-1)
--                     |      |              |
--                  lanac 0  lanac 1      lanac P-1
--
-- Oznake runde putuju kroz iste registre kao i telo, zato svaki lanac sam zna kada mu
-- runda pocinje i kada se zavrsava. Izlazi su po jedan vektor za svaku vrstu signala;
-- lancu p pripada isecak (p+1)*W-1 downto p*W, gde je W sirina jednog signala.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use work.nbody_pkg.all;

entity nbody_distributor is
    generic (
        G_ADDR_BW  : natural  := 10;
        G_P        : positive := 1;
        G_SYSTOLIC : boolean  := false
    );
    port (
        clk         : in  std_logic;
        reset       : in  std_logic;
        -- telo j iz memorije i njegove oznake
        body_x      : in  std_logic_vector(C_POS_BW-1 downto 0);
        body_y      : in  std_logic_vector(C_POS_BW-1 downto 0);
        body_m      : in  std_logic_vector(C_M_BW-1 downto 0);
        body_index  : in  std_logic_vector(G_ADDR_BW-1 downto 0);
        round_base  : in  std_logic_vector(G_ADDR_BW-1 downto 0);
        body_valid  : in  std_logic;
        load_target : in  std_logic;
        round_first : in  std_logic;
        round_last  : in  std_logic;
        -- isto za svaki lanac
        lane_x      : out std_logic_vector(G_P*C_POS_BW-1 downto 0);
        lane_y      : out std_logic_vector(G_P*C_POS_BW-1 downto 0);
        lane_m      : out std_logic_vector(G_P*C_M_BW-1 downto 0);
        lane_index  : out std_logic_vector(G_P*G_ADDR_BW-1 downto 0);
        lane_base   : out std_logic_vector(G_P*G_ADDR_BW-1 downto 0);
        lane_valid  : out std_logic_vector(G_P-1 downto 0);
        lane_load   : out std_logic_vector(G_P-1 downto 0);
        lane_first  : out std_logic_vector(G_P-1 downto 0);
        lane_last   : out std_logic_vector(G_P-1 downto 0)
    );
end nbody_distributor;

architecture Behavioral of nbody_distributor is
    -- sve sto se prenosi uz jedno telo
    type t_body is record
        x     : std_logic_vector(C_POS_BW-1 downto 0);
        y     : std_logic_vector(C_POS_BW-1 downto 0);
        m     : std_logic_vector(C_M_BW-1 downto 0);
        index : std_logic_vector(G_ADDR_BW-1 downto 0);
        base  : std_logic_vector(G_ADDR_BW-1 downto 0);
        valid : std_logic;
        load  : std_logic;
        first : std_logic;
        last  : std_logic;
    end record;

    constant C_EMPTY : t_body := (
        x => (others => '0'), y => (others => '0'), m => (others => '0'),
        index => (others => '0'), base => (others => '0'),
        valid => '0', load => '0', first => '0', last => '0');

    type t_body_array is array (0 to G_P-1) of t_body;
    signal from_memory : t_body;
    signal lane        : t_body_array;      -- telo na ulazu svakog lanca
begin

    from_memory.x     <= body_x;
    from_memory.y     <= body_y;
    from_memory.m     <= body_m;
    from_memory.index <= body_index;
    from_memory.base  <= round_base;
    from_memory.valid <= body_valid;
    from_memory.load  <= load_target;
    from_memory.first <= round_first;
    from_memory.last  <= round_last;

    -- registar R0, isti u oba nacina prenosa
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                lane(0) <= C_EMPTY;
            else
                lane(0) <= from_memory;
            end if;
        end if;
    end process;

    other_lanes : for p in 1 to G_P-1 generate

        broadcast : if not G_SYSTOLIC generate
            lane(p) <= lane(0);
        end generate;

        systolic : if G_SYSTOLIC generate
            process(clk)
            begin
                if rising_edge(clk) then
                    if reset = '1' then
                        lane(p) <= C_EMPTY;
                    else
                        lane(p) <= lane(p-1);
                    end if;
                end if;
            end process;
        end generate;

    end generate;

    outputs : for p in 0 to G_P-1 generate
        lane_x((p+1)*C_POS_BW-1 downto p*C_POS_BW)       <= lane(p).x;
        lane_y((p+1)*C_POS_BW-1 downto p*C_POS_BW)       <= lane(p).y;
        lane_m((p+1)*C_M_BW-1 downto p*C_M_BW)           <= lane(p).m;
        lane_index((p+1)*G_ADDR_BW-1 downto p*G_ADDR_BW) <= lane(p).index;
        lane_base((p+1)*G_ADDR_BW-1 downto p*G_ADDR_BW)  <= lane(p).base;
        lane_valid(p) <= lane(p).valid;
        lane_load(p)  <= lane(p).load;
        lane_first(p) <= lane(p).first;
        lane_last(p)  <= lane(p).last;
    end generate;

end Behavioral;
