----------------------------------------------------------------------------------
-- nbody_block_buffer: bafer integratora za rezultate jednog bloka tela.
--
-- Hardver ima samo port B svake memorije, pa ne moze istovremeno da cita jedno telo i
-- upisuje drugo. Integrator zato procita ceo blok, a rezultati cekaju ovde dok se port
-- ne oslobodi za upis. Bafer radi kao red: prvi upisan rezultat prvi i izlazi.
--
-- Jedna rec cuva X, Y, VX, VY, redni broj tela i oznaku za brisanje mase, ukupno
-- 111 bita za G_ADDR_BW = 10. Sadrzaj se ne resetuje (samo pokazivaci), pa alat moze da
-- ga smesti u LUT memoriju umesto u registre.
--
-- wr_en = '1' upisuje jednu rec. rd_en = '1' vadi najstariju rec, koja je na izlazima u
-- sledecem taktu, uz rd_valid = '1'.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_integ_pkg.all;

entity nbody_block_buffer is
    generic (
        G_ADDR_BW    : natural  := 10;
        G_BLOCK_SIZE : positive := 16
    );
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        -- upis
        wr_en        : in  std_logic;
        wr_index     : in  std_logic_vector(G_ADDR_BW-1 downto 0);
        wr_x, wr_y   : in  signed(C_POS_BW-1 downto 0);
        wr_vx, wr_vy : in  signed(C_V_BW-1 downto 0);
        wr_mass_zero : in  std_logic;
        -- citanje
        rd_en        : in  std_logic;
        rd_valid     : out std_logic;
        rd_index     : out std_logic_vector(G_ADDR_BW-1 downto 0);
        rd_x, rd_y   : out signed(C_POS_BW-1 downto 0);
        rd_vx, rd_vy : out signed(C_V_BW-1 downto 0);
        rd_mass_zero : out std_logic;
        empty        : out std_logic
    );
end nbody_block_buffer;

architecture Behavioral of nbody_block_buffer is
    type t_index is array (0 to G_BLOCK_SIZE-1) of std_logic_vector(G_ADDR_BW-1 downto 0);
    type t_pos   is array (0 to G_BLOCK_SIZE-1) of signed(C_POS_BW-1 downto 0);
    type t_vel   is array (0 to G_BLOCK_SIZE-1) of signed(C_V_BW-1 downto 0);
    signal mem_index          : t_index;
    signal mem_x, mem_y       : t_pos;
    signal mem_vx, mem_vy     : t_vel;
    signal mem_mass_zero      : std_logic_vector(0 to G_BLOCK_SIZE-1);

    signal wr_ptr, rd_ptr     : natural range 0 to G_BLOCK_SIZE-1;
    signal level_r            : natural range 0 to G_BLOCK_SIZE;      -- broj zauzetih reci

    function next_ptr(p : natural) return natural is
    begin
        if p = G_BLOCK_SIZE-1 then
            return 0;
        else
            return p + 1;
        end if;
    end function;
begin

    -- sadrzaj: bez reseta
    process(clk)
    begin
        if rising_edge(clk) then
            if wr_en = '1' then
                mem_index(wr_ptr)     <= wr_index;
                mem_x(wr_ptr)         <= wr_x;
                mem_y(wr_ptr)         <= wr_y;
                mem_vx(wr_ptr)        <= wr_vx;
                mem_vy(wr_ptr)        <= wr_vy;
                mem_mass_zero(wr_ptr) <= wr_mass_zero;
            end if;
            if rd_en = '1' then
                rd_index     <= mem_index(rd_ptr);
                rd_x         <= mem_x(rd_ptr);
                rd_y         <= mem_y(rd_ptr);
                rd_vx        <= mem_vx(rd_ptr);
                rd_vy        <= mem_vy(rd_ptr);
                rd_mass_zero <= mem_mass_zero(rd_ptr);
            end if;
        end if;
    end process;

    -- pokazivaci i popunjenost
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                wr_ptr   <= 0;
                rd_ptr   <= 0;
                level_r  <= 0;
                rd_valid <= '0';
            else
                rd_valid <= rd_en;
                if wr_en = '1' then
                    wr_ptr <= next_ptr(wr_ptr);
                end if;
                if rd_en = '1' then
                    rd_ptr <= next_ptr(rd_ptr);
                end if;
                if wr_en = '1' and rd_en = '0' then
                    level_r <= level_r + 1;
                elsif wr_en = '0' and rd_en = '1' then
                    level_r <= level_r - 1;
                end if;
            end if;
        end if;
    end process;

    empty <= '1' when level_r = 0 else '0';

end Behavioral;
