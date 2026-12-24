# vivado -mode batch -source scripts/create_project.tcl
set root [file normalize [file join [file dirname [info script]] ..]]
create_project rv32i_pipeline $root/build/vivado -part xc7z010clg400-1 -force
set fh [open $root/scripts/files.f]
foreach f [split [string trim [read $fh]] "\n"] { add_files $root/[string trim $f] }
close $fh
add_files $root/rtl/programs.mem
add_files -fileset constrs_1 $root/constraints/timing.xdc
add_files -fileset sim_1 [glob $root/tb/*.sv]
set_property top pipelined_cpu [current_fileset]
set_property top pipelined_cpu_tb [get_filesets sim_1]
update_compile_order -fileset sources_1
