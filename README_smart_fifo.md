# Smart-FIFO asynchrone avec IA predictive - DE0-Nano

Carte : Terasic DE0-Nano (Cyclone IV E EP4CE22F17C6N). Langage : VHDL-93.

## Contenu du dossier

| Dossier | Fichier | Role |
|---|---|---|
| vhdl/ | async_ram.vhd | RAM double port, 2 horloges |
| vhdl/ | gray_pointer.vhd | Pointeurs, code Gray, synchroniseurs, flags full/empty |
| vhdl/ | fifo_ai_engine.vhd | IA : neurone a poids entiers + seuil |
| vhdl/ | smart_async_fifo_top.vhd | Assemble tout (le coeur) |
| vhdl/ | pll_clocks.vhd | PLL 50 MHz -> 100 MHz (wr_clk) et 35 MHz (rd_clk) |
| vhdl/ | de0nano_top.vhd | Top de la carte : trafic + LEDs + interrupteurs |
| sim/ | smart_async_fifo_tb.vhd | Testbench (2 horloges asynchrones 10 ns / 17 ns) |
| sim/ | run_ghdl.sh, run_modelsim.do | Lancer la simulation |
| python/ | smart_fifo_calib.py | Calibrage des poids et seuils |
| quartus/ | de0nano.qpf/.qsf/.sdc | Projet Quartus, broches, contraintes |
| quartus/ | build_and_program.sh | Compiler et programmer en une commande |


