library ieee;
use ieee.std_logic_1164.all;

entity smart_async_fifo_top is
  generic (
    DATA_WIDTH : positive := 8;
    ADDR_WIDTH : positive := 5;
    W_FILL     : integer  := 4;
    W_WR       : integer  := 2;
    W_RD       : integer  := 2;
    BIAS       : integer  := 0;
    T_ON       : integer  := 56;
    T_OFF      : integer  := 44
  );
  port (
    rst_n      : in  std_logic;
    wr_clk     : in  std_logic;
    wr_en      : in  std_logic;
    wr_data    : in  std_logic_vector(DATA_WIDTH-1 downto 0);
    full       : out std_logic;
    ai_warning : out std_logic;
    ai_score   : out std_logic_vector(9 downto 0);
    rd_clk     : in  std_logic;
    rd_en      : in  std_logic;
    rd_data    : out std_logic_vector(DATA_WIDTH-1 downto 0);
    rd_valid   : out std_logic;
    empty      : out std_logic
  );
end entity smart_async_fifo_top;

architecture rtl of smart_async_fifo_top is
  signal wr_rst_ff, rd_rst_ff : std_logic_vector(1 downto 0);
  signal wr_rst_n, rd_rst_n   : std_logic;

  signal wr_addr, rd_addr     : std_logic_vector(ADDR_WIDTH-1 downto 0);
  signal wr_bin, rd_bin       : std_logic_vector(ADDR_WIDTH downto 0);
  signal wr_gray, rd_gray     : std_logic_vector(ADDR_WIDTH downto 0);
  signal rd_bin_in_wr         : std_logic_vector(ADDR_WIDTH downto 0);
  signal wr_accept, rd_accept : std_logic;
  signal full_i, empty_i      : std_logic;
  signal rd_valid_r           : std_logic;
begin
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

  u_wr_ptr : entity work.gray_pointer
    generic map (ADDR_WIDTH => ADDR_WIDTH, IS_WRITE => true)
    port map (
      clk => wr_clk, rst_n => wr_rst_n, inc => wr_en,
      other_gray => rd_gray,
      accept => wr_accept, ptr_addr => wr_addr, ptr_bin => wr_bin,
      ptr_gray => wr_gray, other_bin => rd_bin_in_wr, flag => full_i);

  u_rd_ptr : entity work.gray_pointer
    generic map (ADDR_WIDTH => ADDR_WIDTH, IS_WRITE => false)
    port map (
      clk => rd_clk, rst_n => rd_rst_n, inc => rd_en,
      other_gray => wr_gray,
      accept => rd_accept, ptr_addr => rd_addr, ptr_bin => rd_bin,
      ptr_gray => rd_gray, other_bin => open, flag => empty_i);

  u_ram : entity work.async_ram
    generic map (DATA_WIDTH => DATA_WIDTH, ADDR_WIDTH => ADDR_WIDTH)
    port map (
      wr_clk => wr_clk, wr_en => wr_accept, wr_addr => wr_addr, wr_data => wr_data,
      rd_clk => rd_clk, rd_en => rd_accept, rd_addr => rd_addr, rd_data => rd_data);

  u_ai : entity work.fifo_ai_engine
    generic map (
      ADDR_WIDTH => ADDR_WIDTH, W_FILL => W_FILL, W_WR => W_WR, W_RD => W_RD,
      BIAS => BIAS, T_ON => T_ON, T_OFF => T_OFF)
    port map (
      clk => wr_clk, rst_n => wr_rst_n, wr_fire => wr_accept,
      wr_ptr_bin => wr_bin, rd_ptr_bin_sync => rd_bin_in_wr,
      ai_warning => ai_warning, ai_score => ai_score);

  p_valid : process (rd_clk, rd_rst_n)
  begin
    if rd_rst_n = '0' then
      rd_valid_r <= '0';
    elsif rising_edge(rd_clk) then
      rd_valid_r <= rd_accept;
    end if;
  end process p_valid;

  full     <= full_i;
  empty    <= empty_i;
  rd_valid <= rd_valid_r;
end architecture rtl;
