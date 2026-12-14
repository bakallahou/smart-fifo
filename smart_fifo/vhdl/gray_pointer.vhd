library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity gray_pointer is
  generic (
    ADDR_WIDTH : positive := 5;
    IS_WRITE   : boolean  := true   -- true : ecriture/full ; false : lecture/empty
  );
  port (
    clk        : in  std_logic;
    rst_n      : in  std_logic;
    inc        : in  std_logic;
    other_gray : in  std_logic_vector(ADDR_WIDTH downto 0);
    accept     : out std_logic;
    ptr_addr   : out std_logic_vector(ADDR_WIDTH-1 downto 0);
    ptr_bin    : out std_logic_vector(ADDR_WIDTH downto 0);
    ptr_gray   : out std_logic_vector(ADDR_WIDTH downto 0);
    other_bin  : out std_logic_vector(ADDR_WIDTH downto 0);
    flag       : out std_logic
  );
end entity gray_pointer;

architecture rtl of gray_pointer is

  function bin2gray (b : unsigned) return std_logic_vector is
  begin
    return std_logic_vector(b xor shift_right(b, 1));
  end function;

  function gray2bin (g : std_logic_vector) return unsigned is
    variable b : unsigned(g'range);
  begin
    b(g'high) := g(g'high);
    for i in g'high - 1 downto g'low loop
      b(i) := b(i + 1) xor g(i);
    end loop;
    return b;
  end function;

  function reset_flag (is_wr : boolean) return std_logic is
  begin
    if is_wr then return '0'; else return '1'; end if;
  end function;

  signal bin_r, bin_next   : unsigned(ADDR_WIDTH downto 0);
  signal gray_r, gray_next : std_logic_vector(ADDR_WIDTH downto 0);
  signal sync1, sync2      : std_logic_vector(ADDR_WIDTH downto 0);
  signal flag_r, flag_next : std_logic;
  signal inc_ok            : std_logic;

  attribute altera_attribute : string;
  attribute altera_attribute of sync1 : signal is
    "-name SYNCHRONIZER_IDENTIFICATION ""FORCED IF ASYNCHRONOUS""; -name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON";
  attribute altera_attribute of sync2 : signal is
    "-name DONT_MERGE_REGISTER ON; -name PRESERVE_REGISTER ON";

begin

  inc_ok    <= inc and (not flag_r);
  bin_next  <= bin_r + 1 when inc_ok = '1' else bin_r;
  gray_next <= bin2gray(bin_next);

  g_full : if IS_WRITE generate
    flag_next <= '1' when gray_next = ((not sync2(ADDR_WIDTH downto ADDR_WIDTH-1)) &
                                        sync2(ADDR_WIDTH-2 downto 0)) else '0';
  end generate g_full;

  g_empty : if not IS_WRITE generate
    flag_next <= '1' when gray_next = sync2 else '0';
  end generate g_empty;

  p_reg : process (clk, rst_n)
  begin
    if rst_n = '0' then
      bin_r  <= (others => '0');
      gray_r <= (others => '0');
      sync1  <= (others => '0');
      sync2  <= (others => '0');
      flag_r <= reset_flag(IS_WRITE);
    elsif rising_edge(clk) then
      bin_r  <= bin_next;
      gray_r <= gray_next;
      sync1  <= other_gray;
      sync2  <= sync1;
      flag_r <= flag_next;
    end if;
  end process p_reg;

  accept    <= inc_ok;
  ptr_addr  <= std_logic_vector(bin_r(ADDR_WIDTH-1 downto 0));
  ptr_bin   <= std_logic_vector(bin_r);
  ptr_gray  <= gray_r;
  other_bin <= std_logic_vector(gray2bin(sync2));
  flag      <= flag_r;

end architecture rtl;
