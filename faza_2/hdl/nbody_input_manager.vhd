----------------------------------------------------------------------------------
-- nbody_input_manager: cuva telo i (cilj) jednog lanca i od tela j pravi parove.
--
-- Lanac p u rundi koja pocinje telom i_base racuna ubrzanje tela i = i_base + p.
-- Koordinate cilja cuvaju se u dve banke registara:
--   ACTIVE : cilj tekuce runde, koristi se za sve parove
--   NEXT   : cilj sledece runde (i + P), hvata se usput, kada bas to telo prodje kao telo j
-- Na poslednjem paru runde banke zamenjuju uloge promenom jednog bita (active_sel), bez
-- prepisivanja sadrzaja. Zato izmedju rundi nema ni citanja ciljeva ni pauze.
--
-- Prva runda nema prethodnu, pa njene ciljeve kontroler posalje posebno, uz
-- load_target = '1'; oni idu pravo u banku ACTIVE.
--
-- Ako je sledeci cilj bas poslednje telo runde, upis u NEXT i zamena banaka desavaju se
-- na istoj ivici. To je ispravno: upis i brisanje oznake valid odnose se na razlicite
-- banke. Lanac bez cilja (i >= N) nema ispravnu banku ACTIVE, pa ne daje parove.
--
-- Izlazi su kombinacioni: mux banaka je na ulazu prvog stepena lanca.
----------------------------------------------------------------------------------
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use work.nbody_pkg.all;

entity nbody_input_manager is
    generic (
        G_ADDR_BW : natural  := 10;
        G_P       : positive := 1;
        G_LANE_ID : natural  := 0           -- redni broj lanca p, 0 .. G_P-1
    );
    port (
        clk          : in  std_logic;
        reset        : in  std_logic;
        n_bodies     : in  std_logic_vector(G_ADDR_BW downto 0);
        -- telo j i oznake runde, onako kako stizu do ovog lanca
        body_x       : in  std_logic_vector(C_POS_BW-1 downto 0);
        body_y       : in  std_logic_vector(C_POS_BW-1 downto 0);
        body_m       : in  std_logic_vector(C_M_BW-1 downto 0);
        body_index   : in  std_logic_vector(G_ADDR_BW-1 downto 0);
        round_base   : in  std_logic_vector(G_ADDR_BW-1 downto 0);
        body_valid   : in  std_logic;
        load_target  : in  std_logic;
        round_first  : in  std_logic;
        round_last   : in  std_logic;
        -- par (i, j) za procesni lanac
        xi, yi       : out signed(C_POS_BW-1 downto 0);
        xj, yj       : out signed(C_POS_BW-1 downto 0);
        mj           : out unsigned(C_M_BW-1 downto 0);
        pair_valid   : out std_logic;
        pair_first   : out std_logic;
        pair_last    : out std_logic;
        target_index : out std_logic_vector(G_ADDR_BW-1 downto 0)
    );
end nbody_input_manager;

architecture Behavioral of nbody_input_manager is
    -- i_base + P + p < 3 * 2^G_ADDR_BW, pa su dovoljna dva bita vise od adrese
    constant C_INDEX_BW : natural := G_ADDR_BW + 2;

    type t_bank is array (0 to 1) of std_logic_vector(C_POS_BW-1 downto 0);
    signal bank_x, bank_y : t_bank;
    signal bank_valid     : std_logic_vector(0 to 1);
    signal active_sel     : std_logic;                  -- koja banka je ACTIVE
    signal active         : natural range 0 to 1;
    signal standby        : natural range 0 to 1;       -- druga banka, NEXT

    signal next_index     : unsigned(C_INDEX_BW-1 downto 0);
    signal is_target      : std_logic;                  -- cilj prve runde za ovaj lanac
    signal is_next        : std_logic;                  -- cilj sledece runde
    signal pair           : std_logic;
begin

    active  <= 1 when active_sel = '1' else 0;
    standby <= 0 when active_sel = '1' else 1;

    next_index <= resize(unsigned(round_base), C_INDEX_BW) + (G_P + G_LANE_ID);

    is_target <= '1' when body_valid = '1' and load_target = '1'
                      and unsigned(body_index) = G_LANE_ID else '0';

    pair      <= body_valid and not load_target;

    is_next   <= '1' when pair = '1'
                      and next_index < resize(unsigned(n_bodies), C_INDEX_BW)
                      and next_index = resize(unsigned(body_index), C_INDEX_BW) else '0';

    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                bank_x     <= (others => (others => '0'));
                bank_y     <= (others => (others => '0'));
                bank_valid <= (others => '0');
                active_sel <= '0';
            else
                if is_target = '1' then
                    bank_x(active)     <= body_x;
                    bank_y(active)     <= body_y;
                    bank_valid(active) <= '1';
                end if;

                if is_next = '1' then
                    bank_x(standby)     <= body_x;
                    bank_y(standby)     <= body_y;
                    bank_valid(standby) <= '1';
                end if;

                if pair = '1' and round_last = '1' then
                    bank_valid(active) <= '0';          -- potrosen cilj; banka postaje NEXT
                    active_sel         <= not active_sel;
                end if;
            end if;
        end if;
    end process;

    xi <= signed(bank_x(active));
    yi <= signed(bank_y(active));
    xj <= signed(body_x);
    yj <= signed(body_y);
    mj <= unsigned(body_m);

    pair_valid   <= pair and bank_valid(active);
    pair_first   <= round_first;
    pair_last    <= round_last;
    target_index <= std_logic_vector(unsigned(round_base) + G_LANE_ID);

end Behavioral;
