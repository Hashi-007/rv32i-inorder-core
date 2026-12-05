# Run from the riscv_inorder project directory.
# A single program can take an existing reference trace as its second argument.
onerror {quit -force -code 1}

set selection smoke
if {[info exists 1]} {
    set selection ${1}
}

set program_images [lsort [glob -nocomplain sim/*.hex]]
set stress_mode [expr {$selection eq "stress"}]
set reference_override ""
if {$stress_mode} {
    set first_seed 1
    set seed_count 16
    if {[info exists 2]} { set first_seed ${2} }
    if {[info exists 3]} { set seed_count ${3} }
} elseif {$selection eq "all"} {
    set selected_images $program_images
} elseif {"sim/$selection.hex" in $program_images} {
    set selected_images [list "sim/$selection.hex"]
    if {[info exists 2]} {
        set reference_override ${2}
        if {![file isfile $reference_override]} {
            puts stderr "Reference trace '$reference_override' does not exist."
            quit -force -code 1
        }
    }
} else {
    puts stderr "Unknown test '$selection'. Choose a program from sim, all, or stress."
    quit -force -code 1
}
if {!$stress_mode && [llength $selected_images] == 0} {
    puts stderr "No program images found in sim."
    quit -force -code 1
}

set reference_python python
if {[file isfile sim/.venv/Scripts/python.exe]} {
    set reference_python sim/.venv/Scripts/python.exe
} elseif {[file isfile sim/.venv/bin/python]} {
    set reference_python sim/.venv/bin/python
}

if {![file isdirectory work]} {
    vlib work
}

vlog -sv -work work \
    rtl/pipeline_types_pkg.sv \
    rtl/alu.sv \
    rtl/regfile.sv \
    rtl/if_id_reg.sv \
    rtl/id_ex_reg.sv \
    rtl/ex_mem_reg.sv \
    rtl/mem_wb_reg.sv \
    rtl/fetch.sv \
    rtl/decode.sv \
    rtl/execute.sv \
    rtl/memory.sv \
    rtl/writeback.sv \
    rtl/rv32i_core.sv \
    sim/shared_ram.sv \
    sim/tb_rv32i_core.sv

if {$stress_mode} {
    file mkdir work/stress
    set report [open work/stress/results.txt w]
    puts $report "Stress run started with seed $first_seed and $seed_count programs."
    close $report

    puts "Generating Unicorn traces for $seed_count seeds starting at $first_seed"
    if {[catch {exec $reference_python -B sim/stress.py work/stress $first_seed $seed_count} message]} {
        puts stderr $message
        quit -force -code 1
    }
    puts $message
    set manifest [open work/stress/programs.txt r]
    set selected_images [split [string trim [read $manifest]] "\n"]
    close $manifest
}

set retired 0
set transfers 0
set fetch_waits 0
set data_waits 0
foreach image $selected_images {
    set test_name [file rootname [file tail $image]]
    set wait_seed 0
    if {$stress_mode} {
        set reference "[file rootname $image].reference"
        set seed [string range $test_name 5 end]
        if {$seed % 2} { set wait_seed $seed }
        puts "Running $test_name with memory wait seed $wait_seed"
    } elseif {$reference_override ne ""} {
        set reference $reference_override
        puts "Using reference trace $reference"
    } else {
        set reference "work/$test_name.reference"
        if {[catch {exec $reference_python sim/reference.py $image $reference} message]} {
            puts stderr $message
            quit -force -code 1
        }
        puts $message
    }

    vsim -t 1ps -onfinish stop -voptargs=+acc work.tb_rv32i_core \
        "+test=$test_name" "+image=$image" "+reference=$reference" "+wait_seed=$wait_seed"
    onbreak {resume}
    run -all
    if {[examine -radix unsigned /tb_rv32i_core/test_passed] ne "1"} {
        puts stderr "FAIL RV32I $test_name"
        quit -force -code 1
    }
    incr retired [examine -radix unsigned /tb_rv32i_core/retire_count]
    incr transfers [examine -radix unsigned /tb_rv32i_core/data_transfer_count]
    incr fetch_waits [examine -radix unsigned /tb_rv32i_core/imem_wait_count]
    incr data_waits [examine -radix unsigned /tb_rv32i_core/dmem_wait_count]
    quit -sim
}

set result "PASS RV32I [llength $selected_images] programs, $retired checked retirements, $transfers checked data transfers, $fetch_waits fetch wait cycles, $data_waits data wait cycles"
puts $result
if {$stress_mode} {
    set coverage [open work/stress/coverage.txt r]
    set report [open work/stress/results.txt w]
    puts $report $result
    puts $report ""
    puts -nonewline $report [read $coverage]
    close $coverage
    close $report
}
quit -force -code 0
