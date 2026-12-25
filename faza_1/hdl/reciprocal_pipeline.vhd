----------------------------------------------------------------------------------
-- reciprocal_pipeline: stepeni S4-S6 procesnog lanca, INV = 1 / r^3.
--
--   S4:  R   = floor( sqrt(R2) * 2^C_SQRT_OUT_FRAC )      modul sqrt, 23 takta
--   S5:  R3  = (R2 * R) >> C_S_R3                         (odsecanje)
--   S6:  INV = min( floor(2^40 / R3), 2^32 - 1 )          modul div, 32 takta
--
-- R2 ceka koren u liniji za kasnjenje, da bi se pomnozio bas svojim korenom.
-- Kasnjenje je C_LAT_RECIPROCAL taktova, nova vrednost moze da udje u svakom taktu.
--
-- Zasicenje: za R3 <= C_R3_SAT (256) kolicnik ne staje u 32 bita, sto je van opsega
-- za koji delitelj garantuje rezultat. Taj slucaj se zato prepoznaje pre deljenja, a
-- oznaka putuje uporedo sa deliteljem i na izlazu bira sve jedinice.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;

entity reciprocal_pipeline is
    port (
        clk       : in  std_logic;
        reset     : in  std_logic;
        r2_in     : in  unsigned(C_R2_BW-1 downto 0);
        valid_in  : in  std_logic;
        inv_out   : out unsigned(C_INV_BW-1 downto 0);
        valid_out : out std_logic
    );
end reciprocal_pipeline;

architecture Behavioral of reciprocal_pipeline is
    -- deljenik: jedinica sa C_F_R3 + C_F_INV razlomljenih bita
    constant C_DIVIDEND : std_logic_vector(C_DIV_DIVIDEND_BW-1 downto 0) :=
        std_logic_vector(shift_left(to_unsigned(1, C_DIV_DIVIDEND_BW), C_DIV_ONE_BIT));

    -- S4
    signal root       : std_logic_vector(C_R_BW-1 downto 0);
    signal root_valid : std_logic;
    signal r2_d       : std_logic_vector(C_R2_BW-1 downto 0);
    -- S5
    type t_r3_prod is array (1 to C_LAT_R3) of unsigned(C_R2_BW+C_R_BW-1 downto 0);
    signal r3_prod_r  : t_r3_prod;
    signal r3         : unsigned(C_R3_BW-1 downto 0);
    signal r3_valid   : std_logic;
    signal r3_small   : std_logic;                          -- potrebno je zasicenje
    -- S6
    signal quotient   : std_logic_vector(C_INV_BW-1 downto 0);
    signal small_d    : std_logic;
begin

    ------------------------------------------------------------------ S4: koren
    root_unit : entity work.sqrt(Behavioral_sqrt_pipelined)
        generic map (G_IN_BW => C_SQRT_IN_BW, G_OUT_BW => C_SQRT_OUT_BW,
                     G_OUT_FRAC => C_SQRT_OUT_FRAC)
        port map (clk => clk, reset => reset,
                  d_in => std_logic_vector(r2_in), valid_in => valid_in,
                  d_out => root, valid_out => root_valid);

    r2_delay : entity work.delay_line
        generic map (G_WIDTH => C_R2_BW, G_DELAY => C_LAT_SQRT, G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in => std_logic_vector(r2_in), d_out => r2_d);

    ------------------------------------------------------------------ S5: r^3
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                r3_prod_r <= (others => (others => '0'));
            else
                r3_prod_r(1) <= unsigned(r2_d) * unsigned(root);
                for s in 2 to C_LAT_R3 loop
                    r3_prod_r(s) <= r3_prod_r(s-1);
                end loop;
            end if;
        end if;
    end process;

    r3       <= resize(shift_right(r3_prod_r(C_LAT_R3), C_S_R3), C_R3_BW);
    r3_small <= '1' when r3 <= C_R3_SAT else '0';

    r3_valid_delay : entity work.delay_line
        generic map (G_WIDTH => 1, G_DELAY => C_LAT_R3)
        port map (clk => clk, reset => reset, d_in(0) => root_valid, d_out(0) => r3_valid);

    ------------------------------------------------------------------ S6: deljenje
    div_unit : entity work.div(Behavioral_div_pipelined)
        generic map (G_DIVIDEND_BW => C_DIV_DIVIDEND_BW, G_DIVISOR_BW => C_DIV_DIVISOR_BW,
                     G_QUOT_BW => C_DIV_QUOT_BW)
        port map (clk => clk, reset => reset,
                  dividend => C_DIVIDEND, divisor => std_logic_vector(r3), valid_in => r3_valid,
                  quotient => quotient, valid_out => valid_out);

    small_delay : entity work.delay_line
        generic map (G_WIDTH => 1, G_DELAY => C_LAT_DIV, G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in(0) => r3_small, d_out(0) => small_d);

    inv_out <= (others => '1') when small_d = '1' else unsigned(quotient);

end Behavioral;
