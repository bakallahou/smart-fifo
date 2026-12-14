library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity fifo_ai_engine is
  generic (
    ADDR_WIDTH : positive := 5;
    W_FILL     : integer  := 4;
    W_WR       : integer  := 2;
    W_RD       : integer  := 2;
    BIAS       : integer  := 0;
    T_ON       : integer  := 56;
    T_OFF      : integer  := 44
  );
  port (
    clk             : in  std_logic;
    rst_n           : in  std_logic;
    wr_fire         : in  std_logic;
    wr_ptr_bin      : in  std_logic_vector(ADDR_WIDTH downto 0);
    rd_ptr_bin_sync : in  std_logic_vector(ADDR_WIDTH downto 0);
    ai_warning      : out std_logic;
    ai_score        : out std_logic_vector(9 downto 0)
  );
end entity fifo_ai_engine;

architecture rtl of fifo_ai_engine is
  signal fill    : unsigned(ADDR_WIDTH downto 0);
  signal f_q     : integer range 0 to 15;
  signal win_cnt : unsigned(3 downto 0);
  signal wr_cnt  : unsigned(4 downto 0);
  signal rd_prev : unsigned(ADDR_WIDTH downto 0);
  signal vw_reg  : integer range 0 to 16;
  signal vr_reg  : integer range 0 to 31;
  signal score   : integer range -1024 to 1023;
  signal warn_r  : std_logic;
begin
  assert ADDR_WIDTH >= 4 report "fifo_ai_engine : ADDR_WIDTH doit etre >= 4" severity failure;
  assert T_ON > T_OFF    report "fifo_ai_engine : T_ON doit etre > T_OFF"    severity failure;

  fill <= unsigned(wr_ptr_bin) - unsigned(rd_ptr_bin_sync);
  f_q  <= 15 when fill(ADDR_WIDTH) = '1'
          else to_integer(fill(ADDR_WIDTH-1 downto ADDR_WIDTH-4));

  p_window : process (clk, rst_n)
    variable wr_total : unsigned(4 downto 0);
    variable rd_delta : unsigned(ADDR_WIDTH downto 0);
  begin
    if rst_n = '0' then
      win_cnt <= (others => '0');
      wr_cnt  <= (others => '0');
      rd_prev <= (others => '0');
      vw_reg  <= 0;
      vr_reg  <= 0;
    elsif rising_edge(clk) then
      wr_total := wr_cnt;
      if wr_fire = '1' then
        wr_total := wr_cnt + 1;
      end if;
      win_cnt <= win_cnt + 1;
      if win_cnt = 15 then
        vw_reg  <= to_integer(wr_total);
        wr_cnt  <= (others => '0');
        rd_delta := unsigned(rd_ptr_bin_sync) - rd_prev;
        rd_prev  <= unsigned(rd_ptr_bin_sync);
        if rd_delta > 31 then
          vr_reg <= 31;
        else
          vr_reg <= to_integer(rd_delta);
        end if;
      else
        wr_cnt <= wr_total;
      end if;
    end if;
  end process p_window;

  -- NEURONE : S = wF*F + wW*Vw - wR*Vr + b
  score <= W_FILL * f_q + W_WR * vw_reg - W_RD * vr_reg + BIAS;

  p_threshold : process (clk, rst_n)
  begin
    if rst_n = '0' then
      warn_r <= '0';
    elsif rising_edge(clk) then
      if score >= T_ON then
        warn_r <= '1';
      elsif score < T_OFF then
        warn_r <= '0';
      end if;
    end if;
  end process p_threshold;

  ai_warning <= warn_r;
  ai_score   <= std_logic_vector(to_signed(score, 10));
end architecture rtl;
