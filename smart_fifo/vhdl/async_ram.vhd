library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- RAM double port, deux horloges independantes (M9K sur Cyclone IV)
entity async_ram is
  generic (
    DATA_WIDTH : positive := 8;
    ADDR_WIDTH : positive := 5
  );
  port (
    wr_clk  : in  std_logic;
    wr_en   : in  std_logic;
    wr_addr : in  std_logic_vector(ADDR_WIDTH-1 downto 0);
    wr_data : in  std_logic_vector(DATA_WIDTH-1 downto 0);
    rd_clk  : in  std_logic;
    rd_en   : in  std_logic;
    rd_addr : in  std_logic_vector(ADDR_WIDTH-1 downto 0);
    rd_data : out std_logic_vector(DATA_WIDTH-1 downto 0)
  );
end entity async_ram;

architecture rtl of async_ram is
  type ram_t is array (0 to 2**ADDR_WIDTH - 1) of std_logic_vector(DATA_WIDTH-1 downto 0);
  signal ram       : ram_t := (others => (others => '0'));
  signal rd_data_r : std_logic_vector(DATA_WIDTH-1 downto 0) := (others => '0');

  attribute ramstyle : string;
  attribute ramstyle of ram : signal is "no_rw_check";
begin
  p_write : process (wr_clk)
  begin
    if rising_edge(wr_clk) then
      if wr_en = '1' then
        ram(to_integer(unsigned(wr_addr))) <= wr_data;
      end if;
    end if;
  end process p_write;

  p_read : process (rd_clk)
  begin
    if rising_edge(rd_clk) then
      if rd_en = '1' then
        rd_data_r <= ram(to_integer(unsigned(rd_addr)));
      end if;
    end if;
  end process p_read;

  rd_data <= rd_data_r;
end architecture rtl;
