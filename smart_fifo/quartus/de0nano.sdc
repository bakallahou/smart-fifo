# ---------- Horloge d'entree et PLL ----------
create_clock -name CLOCK_50 -period 20.000 [get_ports CLOCK_50]
derive_pll_clocks
derive_clock_uncertainty

# ---------- Domaines d'horloge asynchrones (c0 = wr_clk 100 MHz, c1 = rd_clk 35 MHz) ----------
set_clock_groups -asynchronous \
  -group [get_clocks {CLOCK_50}] \
  -group [get_clocks {*pll1|clk[0]}] \
  -group [get_clocks {*pll1|clk[1]}]

# ---------- Chemins CDC : pointeurs Gray (tracabilite) ----------
set_false_path -from [get_registers {*u_wr_ptr|gray_r[*]}] \
               -to   [get_registers {*u_rd_ptr|sync1[*]}]
set_false_path -from [get_registers {*u_rd_ptr|gray_r[*]}] \
               -to   [get_registers {*u_wr_ptr|sync1[*]}]

# ---------- Boutons, interrupteurs, LEDs (lents) ----------
set_false_path -from [get_ports {KEY[*]}]
set_false_path -to   [get_ports {LED[*]}]
