library ieee;
use ieee.std_logic_1164.all;
entity pll_clocks is
  port (inclk0 : in std_logic := '0'; c0 : out std_logic; c1 : out std_logic; locked : out std_logic);
end entity;
architecture sim of pll_clocks is
  signal a, b : std_logic := '0';
begin
  a <= not a after 5 ns;
  b <= not b after 14.2857 ns;
  c0 <= a; c1 <= b;
  locked <= '0', '1' after 200 ns;
end architecture;
