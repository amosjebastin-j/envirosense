# EnviroSense - timing constraints (start at 100 MHz; tighten later)
set CLK_PERIOD 10.0
create_clock -name clk -period $CLK_PERIOD [get_ports clk]
set_clock_uncertainty -setup 0.2 [get_clocks clk]
set_clock_uncertainty -hold 0.05 [get_clocks clk]
set_clock_transition  0.1 [get_clocks clk]

set_input_delay  [expr 0.2*$CLK_PERIOD] -clock clk [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]
set_output_delay [expr 0.2*$CLK_PERIOD] -clock clk [all_outputs]

set_false_path -from [get_ports rst_n]
set_load 0.01 [all_outputs]
