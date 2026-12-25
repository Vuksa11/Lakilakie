----------------------------------------------------------------------------------
-- nbody_lane: jedan procesni lanac. U svakom taktu prima jedan par tela (i, j), a za
-- svaku rundu daje ubrzanje tela i.
--
--   par ----> distance ----> reciprocal ----> contribution ----> accumulator --> formatter
--             S1-S3, 4       S4-S6, 57        S7-S8, 4           S9, 1           S10, 1
--   mj -----------------[ kasni 61 ]----------^
--   dx, dy ------------[ kasni 57 ]-----------^
--   first, last, i ----[ kasni 65 ]-------------------------------^
--
-- Rezultat izlazi C_LAT_LANE (67) taktova posle poslednjeg para runde. Lanac ne zna
-- nista o memorijama ni o izboru tela i: oznake prvog i poslednjeg para i indeks tela
-- putuju uz podatke, pa sledeca runda pocinje pre nego sto se prethodna isprazni.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;

entity nbody_lane is
    generic (
        G_ADDR_BW : natural := 10
    );
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        xi, yi       : in  signed(C_POS_BW-1 downto 0);     -- telo i (cilj)
        xj, yj       : in  signed(C_POS_BW-1 downto 0);     -- telo j
        mj           : in  unsigned(C_M_BW-1 downto 0);
        eps2         : in  unsigned(C_R2_BW-1 downto 0);    -- ne menja se tokom obrade
        pair_valid   : in  std_logic;
        pair_first   : in  std_logic;                       -- j = 0
        pair_last    : in  std_logic;                       -- j = N-1
        target_index : in  std_logic_vector(G_ADDR_BW-1 downto 0);
        ax, ay       : out signed(C_A_BW-1 downto 0);
        result_index : out std_logic_vector(G_ADDR_BW-1 downto 0);
        result_valid : out std_logic
    );
end nbody_lane;

architecture Structural of nbody_lane is
    -- izlaz modula distance_pipeline
    signal dx, dy     : signed(C_DX_BW-1 downto 0);
    signal r2         : unsigned(C_R2_BW-1 downto 0);
    signal r2_valid   : std_logic;
    -- izlaz modula reciprocal_pipeline i podaci poravnati sa njim
    signal inv        : unsigned(C_INV_BW-1 downto 0);
    signal inv_valid  : std_logic;
    signal m_d        : std_logic_vector(C_M_BW-1 downto 0);
    signal dx_d, dy_d : std_logic_vector(C_DX_BW-1 downto 0);
    -- izlaz modula contribution_pipeline i oznake poravnate sa njim
    signal cx, cy     : signed(C_C_BW-1 downto 0);
    signal c_valid    : std_logic;
    signal first_d    : std_logic;
    signal last_d     : std_logic;
    signal index_d    : std_logic_vector(G_ADDR_BW-1 downto 0);
    -- izlaz akumulatora
    signal sum_x, sum_y : signed(C_C_BW-1 downto 0);
    signal sum_index    : std_logic_vector(G_ADDR_BW-1 downto 0);
    signal sum_valid    : std_logic;
begin

    ------------------------------------------------------------------ S1-S3
    distance : entity work.distance_pipeline
        port map (clk => clk, reset => reset,
                  xi => xi, yi => yi, xj => xj, yj => yj, eps2 => eps2, valid_in => pair_valid,
                  dx_out => dx, dy_out => dy, r2_out => r2, valid_out => r2_valid);

    ------------------------------------------------------------------ S4-S6
    reciprocal : entity work.reciprocal_pipeline
        port map (clk => clk, reset => reset,
                  r2_in => r2, valid_in => r2_valid, inv_out => inv, valid_out => inv_valid);

    m_delay : entity work.delay_line
        generic map (G_WIDTH => C_M_BW, G_DELAY => C_LAT_DISTANCE + C_LAT_RECIPROCAL,
                     G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in => std_logic_vector(mj), d_out => m_d);

    dx_delay : entity work.delay_line
        generic map (G_WIDTH => C_DX_BW, G_DELAY => C_LAT_RECIPROCAL, G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in => std_logic_vector(dx), d_out => dx_d);

    dy_delay : entity work.delay_line
        generic map (G_WIDTH => C_DX_BW, G_DELAY => C_LAT_RECIPROCAL, G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in => std_logic_vector(dy), d_out => dy_d);

    ------------------------------------------------------------------ S7-S8
    contribution : entity work.contribution_pipeline
        port map (clk => clk, reset => reset,
                  inv_in => inv, m_in => unsigned(m_d),
                  dx_in => signed(dx_d), dy_in => signed(dy_d), valid_in => inv_valid,
                  cx_out => cx, cy_out => cy, valid_out => c_valid);

    ------------------------------------------------------------------ oznake do akumulatora
    first_delay : entity work.delay_line
        generic map (G_WIDTH => 1, G_DELAY => C_LAT_TO_ACC, G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in(0) => pair_first, d_out(0) => first_d);

    last_delay : entity work.delay_line
        generic map (G_WIDTH => 1, G_DELAY => C_LAT_TO_ACC, G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in(0) => pair_last, d_out(0) => last_d);

    index_delay : entity work.delay_line
        generic map (G_WIDTH => G_ADDR_BW, G_DELAY => C_LAT_TO_ACC, G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in => target_index, d_out => index_d);

    ------------------------------------------------------------------ S9
    accumulator : entity work.nbody_accumulator
        generic map (G_ADDR_BW => G_ADDR_BW)
        port map (clk => clk, reset => reset,
                  cx_in => cx, cy_in => cy, valid_in => c_valid,
                  first_in => first_d, last_in => last_d, target_index => index_d,
                  sum_x => sum_x, sum_y => sum_y, sum_index => sum_index, sum_valid => sum_valid);

    ------------------------------------------------------------------ S10
    formatter : entity work.nbody_formatter
        generic map (G_ADDR_BW => G_ADDR_BW)
        port map (clk => clk, reset => reset,
                  sum_x => sum_x, sum_y => sum_y, sum_index => sum_index, sum_valid => sum_valid,
                  ax => ax, ay => ay, result_index => result_index, result_valid => result_valid);

end Structural;
