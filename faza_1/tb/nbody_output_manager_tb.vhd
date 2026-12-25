----------------------------------------------------------------------------------
-- nbody_output_manager_tb: nijedan rezultat ne sme da se izgubi, ponovi ili promeni.
--
-- Svaki lanac daje rezultate sa rastucim rednim brojem, iz kog se racunaju ocekivani ax, ay
-- i adresa. Tri nacina dolaska:
--   0: svi lanci u istom taktu, na svakih P taktova (razvodjenje, najgusci slucaj N = P)
--   1: lanci jedan za drugim (sistolicki prenos)
--   2: samo lanac 0, u svakom taktu: nov rezultat stize bas kada se slot prazni
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;
use work.tb_pkg.all;

entity nbody_output_manager_tb is
    generic (G_P : positive := 4);
end nbody_output_manager_tb;

architecture Test of nbody_output_manager_tb is
    constant C_A      : natural := 10;
    constant C_ROUNDS : natural := 60;
    signal clk        : std_logic := '0';
    signal reset      : std_logic := '1';
    signal lane_ax, lane_ay : std_logic_vector(G_P*C_A_BW-1 downto 0) := (others => '0');
    signal lane_index : std_logic_vector(G_P*C_A-1 downto 0) := (others => '0');
    signal lane_valid : std_logic_vector(G_P-1 downto 0) := (others => '0');
    signal wr_en, write_commit : std_logic;
    signal wr_addr    : std_logic_vector(C_A-1 downto 0);
    signal ax, ay     : std_logic_vector(C_A_BW-1 downto 0);
    signal sent       : natural := 0;
    signal phase_end  : boolean := false;
    signal sim_done   : boolean := false;

    function value(id : natural) return std_logic_vector is
    begin
        return std_logic_vector(to_signed(id*7919 - 1000003, C_A_BW));
    end function;
begin
    clk <= not clk after C_CLK_PERIOD/2 when not sim_done else clk;

    dut : entity work.nbody_output_manager
        generic map (G_ADDR_BW => C_A, G_P => G_P)
        port map (clk => clk, reset => reset, lane_ax => lane_ax, lane_ay => lane_ay,
                  lane_index => lane_index, lane_valid => lane_valid, wr_en => wr_en,
                  wr_addr => wr_addr, ax_out => ax, ay_out => ay, write_commit => write_commit);

    stimulus : process
        variable id : natural;

        procedure put(p, i : natural) is
        begin
            lane_valid(p) <= '1';
            lane_ax((p+1)*C_A_BW-1 downto p*C_A_BW) <= value(i);
            lane_ay((p+1)*C_A_BW-1 downto p*C_A_BW) <= not value(i);
            lane_index((p+1)*C_A-1 downto p*C_A)    <= std_logic_vector(to_unsigned(i, C_A));
        end procedure;
    begin
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        reset <= '0';
        for mode in 0 to 2 loop
            id := 0;
            for r in 1 to C_ROUNDS loop
                for t in 0 to G_P-1 loop
                    lane_valid <= (others => '0');
                    if mode = 0 and t = 0 then
                        for p in 0 to G_P-1 loop
                            put(p, id);
                            id := id + 1;
                        end loop;
                    elsif mode = 1 then
                        put(t, id);
                        id := id + 1;
                    elsif mode = 2 then
                        put(0, id);
                        id := id + 1;
                    end if;
                    wait until rising_edge(clk);
                end loop;
            end loop;
            lane_valid <= (others => '0');
            sent <= id;
            for i in 1 to G_P+3 loop
                wait until rising_edge(clk);
            end loop;
            phase_end <= true;
            wait until rising_edge(clk);
            phase_end <= false;
            wait until rising_edge(clk);
        end loop;
        sim_done <= true;
        wait;
    end process;

    checker : process
        variable written : std_logic_vector(0 to 1023) := (others => '0');
        variable count, id : natural := 0;
        variable checks, errors : natural := 0;
    begin
        wait until rising_edge(clk) or sim_done;
        if sim_done then
            finish("nbody_output_manager_tb P=" & integer'image(G_P), checks, errors);
            wait;
        end if;
        if reset = '0' then
            if write_commit /= wr_en then
                errors := errors + 1;
            end if;
            if wr_en = '1' then
                id     := to_integer(unsigned(wr_addr));
                count  := count + 1;
                checks := checks + 1;
                if written(id) = '1' or ax /= value(id) or ay /= not value(id) then
                    errors := errors + 1;
                    report "GRESKA: pogresan ili ponovljen upis " & integer'image(id) severity error;
                end if;
                written(id) := '1';
            end if;
            if phase_end then
                if count /= sent then
                    errors := errors + 1;
                    report "GRESKA: upisano " & integer'image(count) & ", poslato "
                        & integer'image(sent) severity error;
                end if;
                count   := 0;
                written := (others => '0');
            end if;
        end if;
    end process;
end Test;
