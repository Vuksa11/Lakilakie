----------------------------------------------------------------------------------
-- nbody_output_manager: upisuje rezultate svih P lanaca kroz jedan port za upis.
--
-- Kod razvodjenja (broadcast) svi lanci zavrsavaju rundu u istom taktu, a memorije ax i
-- ay primaju samo jedan rezultat po taktu. Zato svaki lanac ima po jedno mesto (slot) u
-- kome rezultat ceka. U svakom taktu se bira zauzet slot sa najnizim rednim brojem i
-- njegov sadrzaj prelazi u izlazni registar, koji pokrece port za upis.
--
-- Slot se ne moze prepuniti: isti lanac daje nov rezultat najranije N taktova posle
-- prethodnog, a kada postoji sledeca runda vazi N > P, pa se svih P slotova do tada
-- isprazni. Provera ispod u simulaciji prijavljuje gresku ako se to ipak desi.
--
-- Redosled upisa nije bitan, jer adresa putuje uz svaki rezultat. write_commit je '1' u
-- taktu u kome memorija zaista upisuje rezultat; po njemu kontroler broji upise.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use work.nbody_pkg.all;

entity nbody_output_manager is
    generic (
        G_ADDR_BW : natural  := 10;
        G_P       : positive := 1
    );
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        -- rezultati lanaca; lancu p pripada isecak p
        lane_ax      : in  std_logic_vector(G_P*C_A_BW-1 downto 0);
        lane_ay      : in  std_logic_vector(G_P*C_A_BW-1 downto 0);
        lane_index   : in  std_logic_vector(G_P*G_ADDR_BW-1 downto 0);
        lane_valid   : in  std_logic_vector(G_P-1 downto 0);
        -- port za upis u memorije ax i ay
        wr_en        : out std_logic;
        wr_addr      : out std_logic_vector(G_ADDR_BW-1 downto 0);
        ax_out       : out std_logic_vector(C_A_BW-1 downto 0);
        ay_out       : out std_logic_vector(C_A_BW-1 downto 0);
        write_commit : out std_logic
    );
end nbody_output_manager;

architecture Behavioral of nbody_output_manager is
    type t_value is array (0 to G_P-1) of std_logic_vector(C_A_BW-1 downto 0);
    type t_index is array (0 to G_P-1) of std_logic_vector(G_ADDR_BW-1 downto 0);
    signal slot_ax, slot_ay : t_value;
    signal slot_index       : t_index;
    signal slot_valid       : std_logic_vector(0 to G_P-1);

    signal selected : natural range 0 to G_P-1;     -- slot koji se prazni u ovom taktu
    signal any_full : std_logic;                    -- postoji bar jedan zauzet slot
    signal wr_en_r  : std_logic;
begin

    -- prioritet ima lanac sa najnizim rednim brojem: poslednja dodela u petlji pobedjuje
    process(slot_valid)
    begin
        selected <= 0;
        any_full <= '0';
        for p in G_P-1 downto 0 loop
            if slot_valid(p) = '1' then
                selected <= p;
                any_full <= '1';
            end if;
        end loop;
    end process;

    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                slot_ax    <= (others => (others => '0'));
                slot_ay    <= (others => (others => '0'));
                slot_index <= (others => (others => '0'));
                slot_valid <= (others => '0');
                wr_en_r    <= '0';
                wr_addr    <= (others => '0');
                ax_out     <= (others => '0');
                ay_out     <= (others => '0');
            else
                wr_en_r <= any_full;
                if any_full = '1' then
                    wr_addr <= slot_index(selected);
                    ax_out  <= slot_ax(selected);
                    ay_out  <= slot_ay(selected);
                    slot_valid(selected) <= '0';
                end if;

                -- Nov rezultat ima prednost nad praznjenjem: ako stigne bas kada se slot
                -- prazni, stari vec prelazi u izlazni registar, a novi zauzima slot.
                for p in 0 to G_P-1 loop
                    if lane_valid(p) = '1' then
                        slot_ax(p)    <= lane_ax((p+1)*C_A_BW-1 downto p*C_A_BW);
                        slot_ay(p)    <= lane_ay((p+1)*C_A_BW-1 downto p*C_A_BW);
                        slot_index(p) <= lane_index((p+1)*G_ADDR_BW-1 downto p*G_ADDR_BW);
                        slot_valid(p) <= '1';
                    end if;
                end loop;
            end if;
        end if;
    end process;

    wr_en        <= wr_en_r;
    write_commit <= wr_en_r;

    -- synthesis translate_off
    process(clk)
    begin
        if rising_edge(clk) and reset = '0' then
            for p in 0 to G_P-1 loop
                assert not (lane_valid(p) = '1' and slot_valid(p) = '1' and selected /= p)
                    report "nbody_output_manager: prepunjen slot lanca " & integer'image(p)
                    severity error;
            end loop;
        end if;
    end process;
    -- synthesis translate_on

end Behavioral;
