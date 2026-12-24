# 50 MHz. Add PACKAGE_PIN and IOSTANDARD constraints for your board before
# generating a bitstream.
create_clock -name clk -period 20.000 [get_ports clk]
