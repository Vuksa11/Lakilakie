################################################################################
# nbody_integracija.tcl - Vivado projekat i Block Design za sistem sa integracijom u
#                         hardveru i paralelnim lancima (tekst zadatka, odeljak 6)
#
# Napravljen je od datog skripta nbody.tcl, koji i dalje pravi osnovni sistem (odeljak 5).
# Razlike u odnosu na njega:
#   * dodate su memorije za brzine, sa kontrolerima axi_bram_ctrl_vx i axi_bram_ctrl_vy,
#   * omotac se uzima iz direktorijuma hdl_integracija umesto iz hdl,
#   * broj lanaca i nacin prenosa zadaju se ispod, u podesavanjima,
#   * za simulaciju se dodaje nbody_int_tb umesto nbody_tb,
#   * projekat je u posebnom direktorijumu, pa osnovni ostaje sacuvan.
# Imena blokova u Block Design-u su ista, jer ih koristi notebook nbody_pynq.ipynb.
#
# Pokretanje (u Vivadu, prozor Tcl Console, bez otvorenog projekta):
#     cd D:/vlsi/projekat/faza_2
#     source nbody_integracija.tcl
# Bitstream se generise iz GUI-ja, kao i za osnovni sistem.
################################################################################

# ------------------------------------------------------------------ podesavanja
set project_name nbody_vivado_integracija
set fclk_mhz     100        ;# takt programabilne logike (odeljak 5.4 uputstva)
set board_name   ""         ;# npr. "pynq-z2"; prazno = prva pronadjena od poznatih ploca

# generici prosirenog omotaca nbody_bd_wrapper
set wrapper_generics {
    G_P             4
    G_SYSTOLIC      true
    G_BLOCK_SIZE    16
    G_COMBINED_PASS false
}

# primer za simulaciju: direktorijum iz tb/vektori
set sim_case int_n37_k1

set dir     [file normalize [file dirname [info script]]]
set hdl     $dir/hdl
set hdl_int $dir/hdl_integracija
set tb      $dir/tb

# ------------------------------------------------------------------ provera fajlova
foreach f [list $hdl/nbody_pkg.vhd $hdl/nbody_accel.vhd $hdl_int/nbody_bd_wrapper.vhd \
                $tb/nbody_int_tb.vhd $tb/bram_model.vhd $tb/vektori/$sim_case/int_params.txt] {
    if {![file exists $f]} {
        error "Nedostaje fajl $f"
    }
}

# izvorni fajlovi: sve iz hdl_integracija, a iz hdl sve sto nije za simulaciju i sto nije
# zamenjeno fajlom istog naziva iz hdl_integracija
set sim_names {body_ram.vhd RAM_definitions_PK.vhd}
set sources [lsort [glob $hdl_int/*.vhd]]
set replaced {}
foreach f $sources { lappend replaced [file tail $f] }
foreach f [lsort [glob $hdl/*.vhd]] {
    set name [file tail $f]
    if {![string match -nocase *_tb.vhd $name] && [lsearch -exact $sim_names $name] < 0
        && [lsearch -exact $replaced $name] < 0} {
        lappend sources $f
    }
}
set sim_sources [list $tb/bram_model.vhd $tb/nbody_int_tb.vhd]

# sadrzaj svih izvornih fajlova, za proveru entiteta
set code ""
foreach f $sources {
    set fh [open $f]
    append code [read $fh] "\n"
    close $fh
}
foreach e {nbody_accel sqrt div nbody_bd_wrapper} {
    set count [llength [regexp -all -inline -nocase "\\mentity\\s+$e\\s+is\\M" $code]]
    if {$count == 0} {
        error "Ni u jednom izvornom fajlu nema entiteta $e."
    } elseif {$count > 1} {
        error "Entitet $e je definisan $count puta (treba da bude samo jedan fajl sa njim)."
    }
}
set src_list {}
foreach f $sources { lappend src_list [file tail $f] }
set sim_list {}
foreach f $sim_sources { lappend sim_list [file tail $f] }
puts "Izvorni fajlovi:      $src_list"
puts "Simulacioni fajlovi:  $sim_list"

# ------------------------------------------------------------------ projekat
create_project $project_name $dir/$project_name -part xc7z020clg400-1 -force
set_property target_language VHDL [current_project]

# board fajlovi (ako su instalirani); PYNQ ploce rade i bez njih, jer procesorski
# sistem podesava PYNQ slika pri pokretanju, a overlay menja samo programabilnu logiku
set board ""
set candidates [expr {$board_name ne "" ? [list $board_name] : {pynq-z2 pynq-z1 arty-z7-20}}]
foreach k $candidates {
    set board [lindex [get_board_parts -quiet -latest_file_version *$k*] 0]
    if {$board ne ""} { break }
}
if {$board ne ""} {
    set_property board_part $board [current_project]
    puts "Koristi se ploca $board"
} else {
    puts "Board fajlovi nisu pronadjeni; koristi se samo cip xc7z020clg400-1"
}

add_files -norecurse $sources
add_files -fileset sim_1 -norecurse $sim_sources
add_files -fileset sim_1 -norecurse [glob $tb/vektori/$sim_case/*]
set_property top nbody_int_tb [get_filesets sim_1]
update_compile_order -fileset sources_1

# ------------------------------------------------------------------ Block Design
create_bd_design nbody

# procesorski sistem: jedan AXI master port i takt za programabilnu logiku
set ps [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7 ps7]
apply_bd_automation -rule xilinx.com:bd_rule:processing_system7 \
    -config [list make_external "FIXED_IO, DDR" apply_board_preset [expr {$board ne "" ? 1 : 0}] \
                  Master Disable Slave Disable] $ps
set_property -dict [list CONFIG.PCW_USE_M_AXI_GP0 {1} \
                         CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ $fclk_mhz] $ps
if {![catch {get_property CONFIG.PCW_ACT_FPGA0_PERIPHERAL_FREQMHZ $ps} actual]} {
    puts "FCLK_CLK0: trazeno $fclk_mhz MHz, dobijeno $actual MHz"
}

# sedam blok memorija: x, y, m (polozaji i mase), ax, ay (ubrzanja) i vx, vy (brzine)
set memories {x y m ax ay vx vy}
foreach m $memories {
    set ctrl [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_bram_ctrl axi_bram_ctrl_$m]
    set_property -dict [list CONFIG.SINGLE_PORT_BRAM {1} CONFIG.DATA_WIDTH {32} \
                             CONFIG.PROTOCOL {AXI4LITE}] $ctrl
    set mem [create_bd_cell -type ip -vlnv xilinx.com:ip:blk_mem_gen bram_$m]
    set_property -dict [list CONFIG.use_bram_block {BRAM_Controller} \
                             CONFIG.Memory_Type {True_Dual_Port_RAM}] $mem
    connect_bd_intf_net [get_bd_intf_pins $ctrl/BRAM_PORTA] [get_bd_intf_pins $mem/BRAM_PORTA]
}

# GPIO (tabela "Blokovi AXI GPIO" u uputstvu)
set g [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio axi_gpio_ctrl]
set_property -dict [list CONFIG.C_IS_DUAL {1} \
                         CONFIG.C_ALL_OUTPUTS {1}   CONFIG.C_GPIO_WIDTH {32} \
                         CONFIG.C_ALL_OUTPUTS_2 {1} CONFIG.C_GPIO2_WIDTH {32}] $g
set g [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio axi_gpio_param]
set_property -dict [list CONFIG.C_IS_DUAL {1} \
                         CONFIG.C_ALL_OUTPUTS {1}   CONFIG.C_GPIO_WIDTH {32} \
                         CONFIG.C_ALL_INPUTS_2 {1}  CONFIG.C_GPIO2_WIDTH {32}] $g
set g [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio axi_gpio_cycles]
set_property -dict [list CONFIG.C_IS_DUAL {0} \
                         CONFIG.C_ALL_INPUTS {1}    CONFIG.C_GPIO_WIDTH {32}] $g

# omotac (VHDL modul iz projekta)
set wrapper [create_bd_cell -type module -reference nbody_bd_wrapper wrapper]
foreach {name value} $wrapper_generics {
    if {[catch {set_property CONFIG.$name $value $wrapper} message]} {
        error "Generik $name nije postavljen ($message). Upisati vrednost $value kao\
               podrazumevanu u fajl hdl_integracija/nbody_bd_wrapper.vhd i obrisati ga iz\
               liste wrapper_generics na pocetku ovog skripta."
    }
    puts "omotac: $name = $value"
}

# AXI veze: procesor -> interkonekcija -> kontroleri i GPIO (takt i reset automatski)
set axi_blocks {}
foreach m $memories { lappend axi_blocks axi_bram_ctrl_$m }
lappend axi_blocks axi_gpio_ctrl axi_gpio_param axi_gpio_cycles
foreach s $axi_blocks {
    apply_bd_automation -rule xilinx.com:bd_rule:axi4 \
        -config [list Master {/ps7/M_AXI_GP0} Slave "/$s/S_AXI" Clk_master {Auto} \
                      Clk_slave {Auto} Clk_xbar {Auto} intc_ip {New AXI Interconnect} \
                      ddr_seg {Auto} master_apm {0}] \
        [get_bd_intf_pins $s/S_AXI]
}

# port B memorija -> omotac
# Omotac treba da bude Master (kao BRAM kontroler). Ako ga Vivado prepozna kao
# Slave ili ga ne prepozna kao interfejs (zavisi od verzije alata), pinovi se
# povezuju pojedinacno. Izlazni registar memorija je u omotacu, pa je ponasanje isto.
proc connect_bram {m} {
    set name BRAM_[string toupper $m]
    set ifc [get_bd_intf_pins -quiet wrapper/$name]
    if {$ifc eq ""} {
        set mode "nije prepoznat kao interfejs"
    } else {
        set mode [get_property MODE $ifc]
    }
    puts "wrapper/$name: $mode"
    if {$mode eq "Master"} {
        connect_bd_intf_net $ifc [get_bd_intf_pins bram_$m/BRAM_PORTB]
    } else {
        puts "wrapper/$name: povezujem pinove pojedinacno"
        foreach {o b} {clk clkb rst rstb en enb we web addr addrb din dinb dout doutb} {
            connect_bd_net [get_bd_pins wrapper/bram_${m}_$o] [get_bd_pins bram_$m/$b]
        }
    }
}
puts "Interfejsi omotaca: [get_bd_intf_pins -quiet wrapper/*]"
foreach m $memories {
    connect_bram $m
}

# GPIO <-> omotac
connect_bd_net [get_bd_pins axi_gpio_ctrl/gpio_io_o]   [get_bd_pins wrapper/gpio_ctrl]
connect_bd_net [get_bd_pins axi_gpio_ctrl/gpio2_io_o]  [get_bd_pins wrapper/gpio_n]
connect_bd_net [get_bd_pins axi_gpio_param/gpio_io_o]  [get_bd_pins wrapper/gpio_eps2]
connect_bd_net [get_bd_pins wrapper/gpio_status]        [get_bd_pins axi_gpio_param/gpio2_io_i]
connect_bd_net [get_bd_pins wrapper/gpio_cycles]        [get_bd_pins axi_gpio_cycles/gpio_io_i]

# takt i reset omotaca: isti takt kao AXI blokovi, reset iz bloka Processor System Reset
set rst_block [lindex [get_bd_cells -filter {VLNV =~ "*proc_sys_reset*"}] 0]
connect_bd_net [get_bd_pins ps7/FCLK_CLK0] [get_bd_pins wrapper/clk]
connect_bd_net [get_bd_pins $rst_block/peripheral_aresetn] [get_bd_pins wrapper/resetn]

# adrese: svaka memorija 4 KB (1024 reci od 32 bita)
assign_bd_address
foreach seg [get_bd_addr_segs -quiet ps7/Data/*bram_ctrl*] {
    set_property range 4K $seg
}

regenerate_bd_layout
validate_bd_design
save_bd_design

# HDL omotac celog Block Design-a postaje vrh hijerarhije
set bd_file [get_files nbody.bd]
set top_wrapper [make_wrapper -files $bd_file -top]
if {$top_wrapper eq "" || ![file exists $top_wrapper]} {
    # starije i novije verzije Vivada omotac smestaju u .srcs, odnosno .gen direktorijum
    set top_wrapper [lindex [glob -nocomplain $dir/$project_name/*/sources_1/bd/nbody/hdl/nbody_wrapper.vhd] 0]
}
add_files -norecurse $top_wrapper
set_property top nbody_wrapper [current_fileset]
update_compile_order -fileset sources_1

puts ""
puts "Projekat je napravljen: $dir/$project_name"
puts "Sledeci korak: Flow Navigator -> PROGRAM AND DEBUG -> Generate Bitstream"
puts "Zatim kopirati nbody_wrapper.bit (u .runs/impl_1) i nbody.hwh (u .gen ili .srcs,"
puts "sources_1/bd/nbody/hw_handoff) i preimenovati ih u nbody.bit i nbody.hwh."
