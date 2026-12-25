----------------------------------------------------------------------------------
-- nbody_read_delay_tb: oznake moraju da stignu u istom taktu kad i podatak iz memorije.
--
-- Koristi se dati model memorije body_ram. U svaku lokaciju se prvo upise njena adresa, pa
-- podatak iz memorije mora da bude jednak indeksu body_index.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_arch_pkg.all;
use work.tb_pkg.all;

entity nbody_read_delay_tb is
end nbody_read_delay_tb;

architecture Test of nbody_read_delay_tb is
    constant C_ADDR_BW : natural := 6;
    signal clk         : std_logic := '0';
    signal reset       : std_logic := '1';
    signal wr_en       : std_logic := '0';
    signal wr_addr     : std_logic_vector(C_ADDR_BW-1 downto 0) := (others => '0');
    signal wr_data     : std_logic_vector(31 downto 0) := (others => '0');
    signal rd_en       : std_logic := '0';
    signal rd_data     : std_logic_vector(31 downto 0);
    signal rd_addr, base_in : std_logic_vector(C_ADDR_BW-1 downto 0) := (others => '0');
    signal flags_in    : std_logic_vector(3 downto 0) := (others => '0');  -- valid load first last
    signal body_index, base_out : std_logic_vector(C_ADDR_BW-1 downto 0);
    signal flags_out   : std_logic_vector(3 downto 0);
    signal exp_in, exp_out : std_logic_vector(C_ADDR_BW+3 downto 0) := (others => '0');
    signal sim_done    : boolean := false;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    ram : entity work.body_ram
        generic map (G_RAM_WIDTH => 32, G_RAM_DEPTH => 2**C_ADDR_BW)
        port map (clka => clk, wea => wr_en, addra => wr_addr, dina => wr_data,
                  enb => rd_en, addrb => rd_addr, doutb => rd_data);

    dut : entity work.nbody_read_delay
        generic map (G_ADDR_BW => C_ADDR_BW, G_MEM_LATENCY => C_MEM_LATENCY)
        port map (clk => clk, reset => reset, rd_addr => rd_addr, request_valid => flags_in(3),
                  load_target_in => flags_in(2), round_base_in => base_in,
                  round_first_in => flags_in(1), round_last_in => flags_in(0),
                  body_index => body_index, body_valid => flags_out(3),
                  load_target_out => flags_out(2), round_base_out => base_out,
                  round_first_out => flags_out(1), round_last_out => flags_out(0));

    exp_in <= base_in & flags_in;
    expected : entity work.tb_delay
        generic map (G_WIDTH => C_ADDR_BW+4, G_DELAY => C_MEM_LATENCY)
        port map (clk => clk, reset => reset, d_in => exp_in, d_out => exp_out);

    process
        variable seed : t_seed := (23, 24);
        variable a    : std_logic_vector(C_ADDR_BW-1 downto 0);
        variable f    : std_logic_vector(3 downto 0);
        variable checks, errors : natural := 0;
    begin
        for i in natural range 0 to 2**C_ADDR_BW-1 loop
            wr_en   <= '1';
            wr_addr <= std_logic_vector(to_unsigned(i, C_ADDR_BW));
            wr_data <= std_logic_vector(to_unsigned(i, 32));
            wait until rising_edge(clk);
        end loop;
        wr_en <= '0';
        reset <= '0';
        rd_en <= '1';
        for i in 1 to 2000 loop
            random_vector(seed, a);  rd_addr  <= a;
            random_vector(seed, a);  base_in  <= a;
            random_vector(seed, f);  flags_in <= f;
            wait until rising_edge(clk);
            wait for 1 ns;
            if base_out & flags_out /= exp_out then
                errors := errors + 1;
                report "GRESKA: oznake nisu poravnate" severity error;
            end if;
            if flags_out(3) = '1' then
                checks := checks + 1;
                if unsigned(rd_data) /= resize(unsigned(body_index), 32) then
                    errors := errors + 1;
                    report "GRESKA: body_index ne odgovara podatku iz memorije" severity error;
                end if;
            end if;
        end loop;
        finish("nbody_read_delay_tb", checks, errors);
        sim_done <= true;
        wait;
    end process;
end Test;
