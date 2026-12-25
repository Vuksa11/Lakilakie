----------------------------------------------------------------------------------
-- nbody_block_buffer_tb: slucajni upisi i citanja, uz povremeno potpuno punjenje i
-- praznjenje. Redosled i sadrzaj svih polja porede se sa redom u samom testu.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.nbody_integ_pkg.all;
use work.tb_pkg.all;

entity nbody_block_buffer_tb is
    generic (G_BLOCK_SIZE : positive := 16);
end nbody_block_buffer_tb;

architecture Test of nbody_block_buffer_tb is
    constant C_A : natural := 10;
    constant C_W : natural := C_A + 2*C_POS_BW + 2*C_V_BW + 1;
    signal clk      : std_logic := '0';
    signal reset    : std_logic := '1';
    signal wr_en, rd_en : std_logic := '0';
    signal w, r     : std_logic_vector(C_W-1 downto 0) := (others => '0');
    signal rx, ry   : signed(C_POS_BW-1 downto 0);
    signal rvx, rvy : signed(C_V_BW-1 downto 0);
    signal rd_valid, empty : std_logic;
    signal sim_done : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.nbody_block_buffer
        generic map (G_ADDR_BW => C_A, G_BLOCK_SIZE => G_BLOCK_SIZE)
        port map (clk => clk, reset => reset, wr_en => wr_en,
                  wr_index     => w(C_W-1 downto C_W-C_A),
                  wr_x         => signed(w(2*C_V_BW+2*C_POS_BW downto 2*C_V_BW+C_POS_BW+1)),
                  wr_y         => signed(w(2*C_V_BW+C_POS_BW downto 2*C_V_BW+1)),
                  wr_vx        => signed(w(2*C_V_BW downto C_V_BW+1)),
                  wr_vy        => signed(w(C_V_BW downto 1)),
                  wr_mass_zero => w(0),
                  rd_en => rd_en, rd_valid => rd_valid, rd_index => r(C_W-1 downto C_W-C_A),
                  rd_x => rx, rd_y => ry, rd_vx => rvx, rd_vy => rvy, rd_mass_zero => r(0),
                  empty => empty);
    r(C_W-C_A-1 downto 1) <= std_logic_vector(rx) & std_logic_vector(ry)
                           & std_logic_vector(rvx) & std_logic_vector(rvy);

    process
        type t_queue is array (0 to G_BLOCK_SIZE) of std_logic_vector(C_W-1 downto 0);
        variable queue : t_queue;
        variable level : natural := 0;
        variable seed  : t_seed := (33, 34);
        variable v, front : std_logic_vector(C_W-1 downto 0);
        variable wr, rd   : std_logic;
        variable fill     : natural;
        variable checks, errors : natural := 0;
    begin
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        wait for 1 ns;
        reset <= '0';
        for i in 1 to 6000 loop
            -- naizmenicno pretezu upisi i citanja
            if (i / 40) mod 2 = 0 then
                fill := 80;
            else
                fill := 20;
            end if;
            random_bit(seed, fill, wr);
            random_bit(seed, 100 - fill, rd);
            if level = 0 then
                rd := '0';
            end if;
            if level = G_BLOCK_SIZE then
                wr := '0';
            end if;
            random_vector(seed, v);
            w     <= v;
            wr_en <= wr;
            rd_en <= rd;
            front := queue(0);
            wait until rising_edge(clk);
            wait for 1 ns;
            if rd = '1' then
                queue(0 to G_BLOCK_SIZE-1) := queue(1 to G_BLOCK_SIZE);
                level  := level - 1;
                checks := checks + 1;
                if rd_valid /= '1' or r /= front then
                    errors := errors + 1;
                    report "GRESKA: pogresna rec iz bafera" severity error;
                end if;
            elsif rd_valid /= '0' then
                errors := errors + 1;
                report "GRESKA: rd_valid bez citanja" severity error;
            end if;
            if wr = '1' then
                queue(level) := v;
                level := level + 1;
            end if;
            if (empty = '1') /= (level = 0) then
                errors := errors + 1;
                report "GRESKA: pogresna oznaka empty" severity error;
            end if;
        end loop;
        finish("nbody_block_buffer_tb velicina=" & integer'image(G_BLOCK_SIZE), checks, errors);
        sim_done <= true;
        wait;
    end process;
end Test;
