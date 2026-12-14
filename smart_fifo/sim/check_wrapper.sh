#!/bin/sh
# Verifie que le wrapper DE0-Nano compile (avec une PLL factice) - GHDL.
set -e
cd "$(dirname "$0")"
mkdir -p work_w
ghdl -a --std=93 --workdir=work_w ../vhdl/async_ram.vhd ../vhdl/gray_pointer.vhd \
     ../vhdl/fifo_ai_engine.vhd ../vhdl/smart_async_fifo_top.vhd pll_clocks_sim.vhd ../vhdl/de0nano_top.vhd
echo "Wrapper OK (analyse reussie)."
