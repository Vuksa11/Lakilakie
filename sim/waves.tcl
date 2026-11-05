# Signali za vremenski dijagram (ucitava se automatski pri simulaciji)
catch {remove_wave [get_waves *]}
add_wave /traffic_light_tb/clk
add_wave /traffic_light_tb/reset
add_wave /traffic_light_tb/dut/state
add_wave -radix unsigned /traffic_light_tb/dut/counter
add_wave /traffic_light_tb/rc
add_wave /traffic_light_tb/yc
add_wave /traffic_light_tb/gc
add_wave /traffic_light_tb/rp
add_wave /traffic_light_tb/gp
run 53 s
