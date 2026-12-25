----------------------------------------------------------------------------------
-- distance_pipeline: stepeni S1-S3 procesnog lanca, rastojanje tela i i tela j.
--
--   S1:  DX = XJ - XI,  DY = YJ - YI
--   S2:  DX*DX, DY*DY                          (registri iza mnozaca)
--   S3:  R2 = ((DX*DX + DY*DY) >> C_S_R2) + EPS2    (odsecanje posle sabiranja)
--
-- Kasnjenje je C_LAT_DISTANCE taktova, novi par moze da udje u svakom taktu.
-- Izlazi dx_out, dy_out i r2_out pripadaju istom paru. EPS2 je kvadrat konstante
-- omeksavanja i ne menja se dok traje obrada, pa se ne kasni.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;

entity distance_pipeline is
    port (
        clk       : in  std_logic;
        reset     : in  std_logic;
        -- telo i (cilj) i telo j
        xi, yi    : in  signed(C_POS_BW-1 downto 0);
        xj, yj    : in  signed(C_POS_BW-1 downto 0);
        eps2      : in  unsigned(C_R2_BW-1 downto 0);
        valid_in  : in  std_logic;
        dx_out    : out signed(C_DX_BW-1 downto 0);
        dy_out    : out signed(C_DX_BW-1 downto 0);
        r2_out    : out unsigned(C_R2_BW-1 downto 0);
        valid_out : out std_logic
    );
end distance_pipeline;

architecture Behavioral of distance_pipeline is
    -- S1
    signal dx_r, dy_r : signed(C_DX_BW-1 downto 0);
    -- S2
    type t_square is array (1 to C_LAT_SQUARE) of signed(2*C_DX_BW-1 downto 0);
    signal dx2_r, dy2_r : t_square;
    -- S3: kvadrati nisu negativni, pa se sabiraju kao neoznaceni, sa jednim bitom vise
    signal sum  : unsigned(2*C_DX_BW downto 0);
    signal r2_r : unsigned(C_R2_BW-1 downto 0);
    -- DX i DY cekaju da se izracuna R2
    signal dx_d, dy_d : std_logic_vector(C_DX_BW-1 downto 0);
begin

    sum <= resize(unsigned(dx2_r(C_LAT_SQUARE)), sum'length)
         + resize(unsigned(dy2_r(C_LAT_SQUARE)), sum'length);

    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                dx_r  <= (others => '0');
                dy_r  <= (others => '0');
                dx2_r <= (others => (others => '0'));
                dy2_r <= (others => (others => '0'));
                r2_r  <= (others => '0');
            else
                -- S1: prosirenje na 19 bita pre oduzimanja, pa razlika uvek staje
                dx_r <= resize(xj, C_DX_BW) - resize(xi, C_DX_BW);
                dy_r <= resize(yj, C_DX_BW) - resize(yi, C_DX_BW);
                -- S2
                dx2_r(1) <= dx_r * dx_r;
                dy2_r(1) <= dy_r * dy_r;
                for s in 2 to C_LAT_SQUARE loop
                    dx2_r(s) <= dx2_r(s-1);
                    dy2_r(s) <= dy2_r(s-1);
                end loop;
                -- S3
                r2_r <= resize(shift_right(sum, C_S_R2), C_R2_BW) + eps2;
            end if;
        end if;
    end process;

    dx_delay : entity work.delay_line
        generic map (G_WIDTH => C_DX_BW, G_DELAY => C_LAT_SQUARE + C_LAT_R2,
                     G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in => std_logic_vector(dx_r), d_out => dx_d);

    dy_delay : entity work.delay_line
        generic map (G_WIDTH => C_DX_BW, G_DELAY => C_LAT_SQUARE + C_LAT_R2,
                     G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in => std_logic_vector(dy_r), d_out => dy_d);

    valid_delay : entity work.delay_line
        generic map (G_WIDTH => 1, G_DELAY => C_LAT_DISTANCE)
        port map (clk => clk, reset => reset, d_in(0) => valid_in, d_out(0) => valid_out);

    dx_out <= signed(dx_d);
    dy_out <= signed(dy_d);
    r2_out <= r2_r;

end Behavioral;
