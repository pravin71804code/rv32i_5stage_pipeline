# Synthesis, place and route. Reports go to build/impl.
# vivado -mode batch -source scripts/build.tcl
set root [file normalize [file join [file dirname [info script]] ..]]
file mkdir $root/build/impl
file copy -force $root/scripts/full_rom.mem $root/build/impl
cd $root/build/impl
set fh [open $root/scripts/files.f]
foreach f [split [string trim [read $fh]] "\n"] { read_verilog -sv $root/[string trim $f] }
close $fh
# full_rom.mem uses every instruction type, so synthesis cannot trim the core
read_mem $root/scripts/full_rom.mem
read_xdc $root/constraints/timing.xdc
synth_design -top pipelined_cpu -part xc7z010clg400-1 -generic IMEM_INIT=full_rom.mem
opt_design
place_design
route_design
report_utilization -file utilization.rpt
report_timing_summary -file timing.rpt
write_checkpoint -force routed.dcp
puts "WNS [get_property SLACK [get_timing_paths -setup]] ns, WHS [get_property SLACK [get_timing_paths -hold]] ns"
