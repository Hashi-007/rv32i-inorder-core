set script_dir [file dirname [file normalize [info script]]]
set root [file dirname $script_dir]
set out [file join $root build vivado]
file mkdir $out
set rtl [file join $root rtl]
set part xc7a35tcpg236-1
set sources [list \
    pipeline_types_pkg.sv alu.sv regfile.sv if_id_reg.sv id_ex_reg.sv \
    ex_mem_reg.sv mem_wb_reg.sv fetch.sv decode.sv execute.sv memory.sv \
    writeback.sv rv32i_core.sv]

foreach source $sources {
    read_verilog -sv [file join $rtl $source]
}
read_xdc [file join $script_dir clock.xdc]
synth_design -top rv32i_core -part $part -mode out_of_context
report_utilization -file [file join $out synthesized_utilization.rpt]
if {[llength [get_clocks -quiet core_clk]] != 1} {
    error "The 10 ns core clock constraint did not load."
}

opt_design
place_design
puts "CORE_PLACED_OOC"
route_design
puts "CORE_ROUTED_OOC"

report_utilization -file [file join $out utilization.rpt]
report_utilization -hierarchical -file [file join $out utilization_hierarchical.rpt]
report_route_status -file [file join $out route_status.rpt]
report_timing_summary -file [file join $out timing_summary.rpt]
report_timing -from [all_registers] -to [all_registers] \
    -delay_type max -max_paths 5 -file [file join $out register_paths.rpt]
write_checkpoint -force [file join $out rv32i_core_routed.dcp]

set setup_path [get_timing_paths -quiet -from [all_registers] -to [all_registers] -delay_type max -max_paths 1]
if {[llength $setup_path] == 0} { error "No register-to-register setup path was analyzed." }
puts "CORE_OOC_PASS part=$part clock_period_ns=[get_property PERIOD [get_clocks core_clk]] worst_reg_setup_slack_ns=[get_property SLACK $setup_path]"
exit 0


