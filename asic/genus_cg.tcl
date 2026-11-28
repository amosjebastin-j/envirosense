# =============================================================================
# EnviroSense - Cadence Genus synthesis script
# Run from the asic/ folder:   genus -f genus.tcl -log logs/genus.log
# EDIT THE 3 LINES BELOW for the lab's PDK (ask the lab staff / check README).
# Common academic paths:  /home/install/FOUNDRY/digital/90nm/dig/lib/
#                         /home/install/FOUNDRY/digital/45nm/dig/lib/
# =============================================================================
set LIB_PATH  "/home/install/FOUNDRY/digital/90nm/dig/lib"
set LIB_FILE  "slow.lib"
set TOP       [expr {[info exists ::env(TOP)] ? $::env(TOP) : "systolic_array"}]

file mkdir reports outputs logs

set_db init_lib_search_path $LIB_PATH
set_db init_hdl_search_path ../rtl
set_db information_level 7

read_libs $LIB_FILE
read_hdl -sv [glob ../rtl/*.sv]
elaborate $TOP
check_design -unresolved

read_sdc constraints.sdc

set_db syn_generic_effort medium
set_db syn_map_effort     medium
set_db syn_opt_effort     medium

set_db lp_insert_clock_gating true
syn_generic
syn_map
syn_opt

report_timing -nworst 5  > reports/${TOP}_cgtiming.rpt
report_area              > reports/${TOP}_cgarea.rpt
report_power             > reports/${TOP}_cgpower.rpt
report_gates             > reports/${TOP}_cggates.rpt
report_qor               > reports/${TOP}_cgqor.rpt

write_hdl                > outputs/${TOP}_cgnetlist.v
write_sdc                > outputs/${TOP}.sdc
write_design -innovus -base_name outputs/innovus/${TOP}

puts "==== DONE: see reports/ and outputs/ ===="
exit
