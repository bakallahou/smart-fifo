#!/bin/sh
# Simulation du coeur (sans PLL) avec GHDL + visualisation GTKWave.
set -e
cd "$(dirname "$0")"
mkdir -p work
ghdl -a --std=93 --workdir=work ../vhdl/async_ram.vhd ../vhdl/gray_pointer.vhd \
     ../vhdl/fifo_ai_engine.vhd ../vhdl/smart_async_fifo_top.vhd smart_async_fifo_tb.vhd
ghdl -e --std=93 --workdir=work smart_async_fifo_tb
ghdl -r --std=93 --workdir=work smart_async_fifo_tb --wave=sim.ghw
echo "Simulation terminee. Pour voir les ondes : gtkwave sim.ghw"
