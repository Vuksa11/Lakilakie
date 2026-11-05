# Pokretanje: vivado -mode batch -source create_project.tcl
set dir [file dirname [file normalize [info script]]]
create_project traffic_light $dir/vivado -part xc7z020clg400-1 -force
set_property target_language VHDL [current_project]
add_files -norecurse $dir/src/traffic_light.vhd
add_files -fileset sim_1 -norecurse $dir/sim/traffic_light_tb.vhd
set_property top traffic_light [current_fileset]
set_property top traffic_light_tb [get_filesets sim_1]
set_property -name {xsim.simulate.custom_tcl} -value $dir/sim/waves.tcl -objects [get_filesets sim_1]
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
