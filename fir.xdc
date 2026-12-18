
# 500 MHz clock constraint
#create_clock -name fir_clk -period 2.000 [get_ports clk]

# 125 MHz clock constraint
#create_clock -name fir_clk -period 8.000 [get_ports clk]

# 450 MHz clock constraint (target)
#create_clock -name fir_clk -period 2.222 [get_ports clk]
# 400 MHz clock constraint (target)
create_clock -name fir_clk -period 2.500 [get_ports clk]

# Clock uncertainty (setup only: applying it to hold adds false pessimism
# on 0-level register-to-register / DSP cascade paths)
set_clock_uncertainty -setup 0.100 [get_clocks fir_clk]
