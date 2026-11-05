Lab - Kontroler semafora, prvi deo

src/traffic_light.vhd     - masina stanja (C_SECOND = 8 za simulaciju,
                            promeniti na 125_000_000 pre implementacije na ploci)
sim/traffic_light_tb.vhd  - testbench, takt 8 Hz, self-checking (assert),
                            dva puna ciklusa (2 x 22 s) + reset usred rada
sim/waves.tcl             - signali za talasne oblike (clk, reset, state, counter, izlazi)
vivado/traffic_light.xpr  - Vivado 2024.1 projekat, xc7z020clg400-1

Simulacija: otvori vivado/traffic_light.xpr -> Run Simulation -> Run Behavioral
Simulation. Talasni oblici se sami dodaju i simulacija se pusti 53 s.
U Tcl konzoli treba da se vide poruke "OK: <stanje>" i nijedan "Error".
