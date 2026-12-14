library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity de0nano_top is
  port (
    CLOCK_50 : in  std_logic;
    KEY      : in  std_logic_vector(1 downto 0);
    LED      : out std_logic_vector(7 downto 0)
  );
end entity de0nano_top;

architecture rtl of de0nano_top is

  component pll_clocks is
    port (
      inclk0 : in  std_logic;
      c0     : out std_logic;   -- 100 MHz : wr_clk
      c1     : out std_logic;   -- 35 MHz  : rd_clk
      locked : out std_logic
    );
  end component;

  signal wr_clk, rd_clk, pll_locked : std_logic;
  signal rst_n                      : std_logic;
  signal wr_rst_ff, rd_rst_ff       : std_logic_vector(1 downto 0);
  signal wr_rst_n, rd_rst_n         : std_logic;

  signal wr_en_r, rd_en_r           : std_logic;
  signal fifo_full, fifo_empty      : std_logic;
  signal rd_valid, ai_warning       : std_logic;
  signal wr_data, rd_data           : std_logic_vector(7 downto 0);
  signal ai_score                   : std_logic_vector(9 downto 0);

  signal lfsr    : std_logic_vector(15 downto 0);
  signal seq     : unsigned(7 downto 0);
  signal sw0_ff  : std_logic_vector(1 downto 0);

  -- Mode de test choisi avec KEY1 (domaine CLOCK_50)
  signal key1_ff : std_logic_vector(2 downto 0) := "111";
  signal mode    : unsigned(1 downto 0) := "00";
  signal burst_q : std_logic := '0';
  signal rsel_g  : std_logic_vector(1 downto 0) := "00";   -- mode en code Gray
  signal rsel_bin: std_logic_vector(1 downto 0);
  signal div     : unsigned(2 downto 0);
  signal swr_ff1 : std_logic_vector(1 downto 0);
  signal swr_ff2 : std_logic_vector(1 downto 0);
  signal expected: unsigned(7 downto 0);
  signal err_r   : std_logic;

  signal score_leds : std_logic_vector(3 downto 0);
begin

  u_pll : pll_clocks
    port map (inclk0 => CLOCK_50, c0 => wr_clk, c1 => rd_clk, locked => pll_locked);

  rst_n <= KEY(0) and pll_locked;

  -- KEY1 (anti-rebond materiel) : chaque appui change de mode
  --   00 = repos (ecriture moderee, lecture rapide)
  --   01 = rafale, lecture 1 sur 2
  --   10 = rafale, lecture 1 sur 4
  --   11 = rafale, lecture 1 sur 8
  -- Le mode est envoye vers rd_clk en code Gray (un seul bit change a la fois).
  p_mode : process (CLOCK_50)
  begin
    if rising_edge(CLOCK_50) then
      key1_ff <= key1_ff(1 downto 0) & KEY(1);
      if key1_ff(2) = '1' and key1_ff(1) = '0' then     -- front descendant = appui
        mode <= mode + 1;
      end if;
      burst_q <= mode(1) or mode(0);
      rsel_g  <= mode(1) & (mode(1) xor mode(0));
    end if;
  end process p_mode;

  -- Decodage Gray -> binaire dans le domaine rd_clk
  rsel_bin <= swr_ff2(1) & (swr_ff2(1) xor swr_ff2(0));

  p_wr_rst : process (wr_clk, rst_n)
  begin
    if rst_n = '0' then
      wr_rst_ff <= "00";
    elsif rising_edge(wr_clk) then
      wr_rst_ff <= wr_rst_ff(0) & '1';
    end if;
  end process p_wr_rst;
  wr_rst_n <= wr_rst_ff(1);

  p_rd_rst : process (rd_clk, rst_n)
  begin
    if rst_n = '0' then
      rd_rst_ff <= "00";
    elsif rising_edge(rd_clk) then
      rd_rst_ff <= rd_rst_ff(0) & '1';
    end if;
  end process p_rd_rst;
  rd_rst_n <= rd_rst_ff(1);

  u_fifo : entity work.smart_async_fifo_top
    generic map (
      DATA_WIDTH => 8, ADDR_WIDTH => 5,
      W_FILL => 2, W_WR => 0, W_RD => 0, BIAS => 0, T_ON => 24, T_OFF => 8)
    port map (
      rst_n => rst_n,
      wr_clk => wr_clk, wr_en => wr_en_r, wr_data => wr_data,
      full => fifo_full, ai_warning => ai_warning, ai_score => ai_score,
      rd_clk => rd_clk, rd_en => rd_en_r, rd_data => rd_data,
      rd_valid => rd_valid, empty => fifo_empty);

  wr_data <= std_logic_vector(seq);

  p_producer : process (wr_clk, wr_rst_n)
  begin
    if wr_rst_n = '0' then
      lfsr    <= x"ACE1";
      seq     <= (others => '0');
      sw0_ff  <= "00";
      wr_en_r <= '0';
    elsif rising_edge(wr_clk) then
      sw0_ff <= sw0_ff(0) & burst_q;
      lfsr   <= lfsr(14 downto 0) & (lfsr(15) xor lfsr(13) xor lfsr(12) xor lfsr(10));
      if wr_en_r = '1' and fifo_full = '0' then
        seq <= seq + 1;
      end if;
      if sw0_ff(1) = '1' then
        wr_en_r <= '1';
      elsif lfsr(1 downto 0) = "00" then
        wr_en_r <= '1';
      else
        wr_en_r <= '0';
      end if;
    end if;
  end process p_producer;

  p_consumer : process (rd_clk, rd_rst_n)
  begin
    if rd_rst_n = '0' then
      div      <= (others => '0');
      swr_ff1  <= "00";
      swr_ff2  <= "00";
      rd_en_r  <= '0';
      expected <= (others => '0');
      err_r    <= '0';
    elsif rising_edge(rd_clk) then
      swr_ff1 <= rsel_g;
      swr_ff2 <= swr_ff1;
      div     <= div + 1;
      if rsel_bin = "00" then
        rd_en_r <= '1';
      elsif rsel_bin = "01" then
        rd_en_r <= not div(0);
      elsif rsel_bin = "10" then
        if div(1 downto 0) = "00" then rd_en_r <= '1'; else rd_en_r <= '0'; end if;
      else
        if div = "000" then rd_en_r <= '1'; else rd_en_r <= '0'; end if;
      end if;
      if rd_valid = '1' then
        if rd_data /= std_logic_vector(expected) then
          err_r <= '1';
        end if;
        expected <= expected + 1;
      end if;
    end if;
  end process p_consumer;

  -- Avec W_FILL=2 : S = 2*F, donc ai_score(4 downto 1) = F (remplissage 0..15)
  score_leds <= "0000" when ai_score(9) = '1' else ai_score(4 downto 1);

  LED(0)          <= ai_warning;
  LED(1)          <= fifo_full;
  LED(2)          <= fifo_empty;
  LED(3)          <= err_r;
  LED(7 downto 4) <= score_leds;
end architecture rtl;
