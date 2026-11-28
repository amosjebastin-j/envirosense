# =============================================================================
# EnviroSense - Cadence Innovus place-and-route script (gpdk090, Innovus 17.1)
# Run from asic/:   /home/install/INNOVUS171/bin/innovus -files innovus.tcl -log logs/innovus.log
# Uses the Genus netlist in outputs/. Consolidates the settings that were proven
# in the interactive lab session (CTS cells/targets, OCV, hold fixing, GDS merge).
# =============================================================================
set TOP      [expr {[info exists ::env(TOP)] ? $::env(TOP) : "systolic_array"}]
set NETLIST  outputs/${TOP}_netlist.v
set LEF      /home/install/FOUNDRY/digital/90nm/dig/lef/gsclib090_translated.lef

file mkdir reports/innovus outputs

# ---------------- 1. Import design
set init_lef_file    $LEF
set init_verilog     $NETLIST
set init_top_cell    $TOP
set init_pwr_net     VDD
set init_gnd_net     VSS
set init_mmmc_file   mmmc.tcl
init_design

globalNetConnect VDD -type pgpin -pin VDD -inst * -override
globalNetConnect VSS -type pgpin -pin VSS -inst * -override
globalNetConnect VDD -type tiehi -inst * -override
globalNetConnect VSS -type tielo -inst * -override

# ---------------- 2. Floorplan: 70% utilisation, square core, 12um margin
floorPlan -r 1.0 0.70 12 12 12 12

# ---------------- 3. Power: core ring + vertical stripes + rails
addRing -nets {VDD VSS} -type core_rings -follow core \
        -layer {top Metal9 bottom Metal9 left Metal8 right Metal8} \
        -width 2 -spacing 1 -offset 1
addStripe -nets {VDD VSS} -layer Metal8 -direction vertical \
        -width 1 -spacing 1 -set_to_set_distance 60 -start_from left -start_offset 20
sroute -connect {corePin} -nets {VDD VSS}

# ---------------- 4. Placement (IO pins placed automatically)
setPlaceMode -place_global_place_io_pins true
placeDesign
optDesign -preCTS -outDir reports/innovus/preCTS

# ---------------- 5. Clock tree synthesis (gpdk090 clock cells)
setDontUse CLKBUF* false
setDontUse CLKINV* false
set_ccopt_property buffer_cells   {CLKBUFX2 CLKBUFX3 CLKBUFX4 CLKBUFX6 CLKBUFX8 CLKBUFX12 CLKBUFX16 CLKBUFX20}
set_ccopt_property inverter_cells {CLKINVX1 CLKINVX2 CLKINVX3 CLKINVX4 CLKINVX6 CLKINVX8 CLKINVX12 CLKINVX16 CLKINVX20}
set_ccopt_property target_max_trans 0.4
set_ccopt_property target_skew      0.15
ccopt_design
optDesign -postCTS -outDir reports/innovus/postCTS
optDesign -postCTS -hold -outDir reports/innovus/postCTS_hold

# ---------------- 6. Routing
routeDesign
setExtractRCMode -engine postRoute
setAnalysisMode -analysisType onChipVariation -cppr both
setOptMode -holdFixingCells {DLY1X1 DLY1X4 DLY2X1 DLY2X4 BUFX2 BUFX3 BUFX4}
optDesign -postRoute -outDir reports/innovus/postRoute
optDesign -postRoute -hold -outDir reports/innovus/postRoute_hold

# ---------------- 7. Fillers + checks
addFiller -cell {FILL64 FILL32 FILL16 FILL8 FILL4 FILL2 FILL1} -prefix FILLER
verifyConnectivity -report reports/innovus/connectivity.rpt
verify_drc -report reports/innovus/drc.rpt

# ---------------- 8. Signoff-style reports
timeDesign -postRoute       -outDir reports/innovus/final_setup
timeDesign -postRoute -hold -outDir reports/innovus/final_hold
report_power -outfile reports/innovus/power.rpt
report_area  > reports/innovus/area.rpt
summaryReport -noHtml -outfile reports/innovus/summary.rpt

# ---------------- 9. Save
saveDesign  outputs/${TOP}_final.enc
saveNetlist outputs/${TOP}_pnr.v
write_sdf   outputs/${TOP}.sdf

# ---------------- 10. GDSII (merge the standard-cell layouts)
set GDS_LIB /home/install/FOUNDRY/digital/90nm/dig/gds/gsclib090.gds
streamOut outputs/${TOP}.gds -merge $GDS_LIB -units 2000 -mode ALL

puts "==== INNOVUS DONE: see reports/innovus/ ===="
