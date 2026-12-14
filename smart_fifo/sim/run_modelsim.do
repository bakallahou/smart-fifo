# ModelSim / Questa : cd dans ce dossier puis "do run_modelsim.do"
vlib work
vcom -93 ../vhdl/async_ram.vhd ../vhdl/gray_pointer.vhd ../vhdl/fifo_ai_engine.vhd ../vhdl/smart_async_fifo_top.vhd smart_async_fifo_tb.vhd
vsim work.smart_async_fifo_tb
add wave -radix unsigned /smart_async_fifo_tb/wr_clk /smart_async_fifo_tb/rd_clk
add wave /smart_async_fifo_tb/wr_en /smart_async_fifo_tb/rd_en /smart_async_fifo_tb/full /smart_async_fifo_tb/empty
add wave -radix decimal /smart_async_fifo_tb/ai_score
add wave /smart_async_fifo_tb/ai_warning /smart_async_fifo_tb/rd_valid
run -all
