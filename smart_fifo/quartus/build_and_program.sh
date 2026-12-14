#!/bin/sh
# Compile en ligne de commande puis programme la DE0-Nano (USB-Blaster).
# Prerequis : Quartus Prime Lite installe et "quartus_sh" dans le PATH.
set -e
cd "$(dirname "$0")"
quartus_sh --flow compile de0nano
quartus_pgm -c USB-Blaster -m JTAG -o "p;output_files/de0nano.sof"
