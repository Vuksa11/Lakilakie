----------------------------------------------------------------------------------
-- contribution_pipeline: stepeni S7-S8 procesnog lanca, doprinos jednog para tela.
--
--   S7:  K  = (M * INV + 2^(C_S_K-1)) >> C_S_K         (zaokruzivanje na najblizi)
--   S8:  CX = (K * DX  + 2^(C_S_C-1)) >> C_S_C
--        CY = (K * DY  + 2^(C_S_C-1)) >> C_S_C
--
-- K se racuna jednom i koristi u oba mnozenja. DX i DY cekaju K u liniji za kasnjenje.
-- Kasnjenje je C_LAT_CONTRIBUTION taktova, novi podaci mogu da udju u svakom taktu.
-- U svakoj fazi poslednji registar cuva zaokruzenu vrednost, a svi pre njega proizvod.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_arch_pkg.all;

entity contribution_pipeline is
    port (
        clk       : in  std_logic;
        reset     : in  std_logic;
        inv_in    : in  unsigned(C_INV_BW-1 downto 0);
        m_in      : in  unsigned(C_M_BW-1 downto 0);
        dx_in     : in  signed(C_DX_BW-1 downto 0);
        dy_in     : in  signed(C_DX_BW-1 downto 0);
        valid_in  : in  std_logic;
        cx_out    : out signed(C_C_BW-1 downto 0);
        cy_out    : out signed(C_C_BW-1 downto 0);
        valid_out : out std_logic
    );
end contribution_pipeline;

architecture Behavioral of contribution_pipeline is
    -- S7
    type t_k_prod is array (1 to C_LAT_K-1) of unsigned(C_M_BW+C_INV_BW-1 downto 0);
    signal k_prod_r : t_k_prod;
    signal k_r      : unsigned(C_K_BW-1 downto 0);
    signal dx_d, dy_d : std_logic_vector(C_DX_BW-1 downto 0);
    -- S8: K je neoznacen, pa se ispred njega dopisuje nula kao bit znaka
    type t_c_prod is array (1 to C_LAT_C-1) of signed(C_K_BW+C_DX_BW downto 0);
    signal k_signed : signed(C_K_BW downto 0);
    signal cx_prod_r, cy_prod_r : t_c_prod;
    signal cx_r, cy_r : signed(C_C_BW-1 downto 0);
begin

    assert C_LAT_K >= 2 and C_LAT_C >= 2
        report "contribution_pipeline: C_LAT_K i C_LAT_C moraju biti najmanje 2" severity failure;

    k_signed <= signed('0' & k_r);

    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                k_prod_r  <= (others => (others => '0'));
                k_r       <= (others => '0');
                cx_prod_r <= (others => (others => '0'));
                cy_prod_r <= (others => (others => '0'));
                cx_r      <= (others => '0');
                cy_r      <= (others => '0');
            else
                -- S7
                k_prod_r(1) <= m_in * inv_in;
                for s in 2 to C_LAT_K-1 loop
                    k_prod_r(s) <= k_prod_r(s-1);
                end loop;
                k_r <= resize(round_shift(k_prod_r(C_LAT_K-1), C_S_K), C_K_BW);
                -- S8
                cx_prod_r(1) <= k_signed * signed(dx_d);
                cy_prod_r(1) <= k_signed * signed(dy_d);
                for s in 2 to C_LAT_C-1 loop
                    cx_prod_r(s) <= cx_prod_r(s-1);
                    cy_prod_r(s) <= cy_prod_r(s-1);
                end loop;
                cx_r <= resize(round_shift(cx_prod_r(C_LAT_C-1), C_S_C), C_C_BW);
                cy_r <= resize(round_shift(cy_prod_r(C_LAT_C-1), C_S_C), C_C_BW);
            end if;
        end if;
    end process;

    dx_delay : entity work.delay_line
        generic map (G_WIDTH => C_DX_BW, G_DELAY => C_LAT_K, G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in => std_logic_vector(dx_in), d_out => dx_d);

    dy_delay : entity work.delay_line
        generic map (G_WIDTH => C_DX_BW, G_DELAY => C_LAT_K, G_RESET => C_RESET_DATA)
        port map (clk => clk, reset => reset, d_in => std_logic_vector(dy_in), d_out => dy_d);

    valid_delay : entity work.delay_line
        generic map (G_WIDTH => 1, G_DELAY => C_LAT_CONTRIBUTION)
        port map (clk => clk, reset => reset, d_in(0) => valid_in, d_out(0) => valid_out);

    cx_out <= cx_r;
    cy_out <= cy_r;

end Behavioral;
