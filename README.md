# N-body akcelerator (VHDL-93)

Kod prati `arhitektura/VLSI_nbody_arhitektura.md`: jedan modul po fajlu, a `nbody_accel.vhd` ih
samo povezuje. Podeljen je po fazama iz tabele 1 u `Zadatak.pdf`.

| Folder | Šta sadrži | Odeljci zadatka |
|---|---|---|
| `faza_1/` | koren, deljenje i akcelerator sa jednim procesnim lancem, u simulaciji | 2, 3, 4 |
| `faza_2/` | sistem za PYNQ ploču, paralelni lanci i integracija u hardveru | 5, 6 |

Svaki folder je celina i može da se kopira ili preda zasebno. Moduli iz faze 1 zato postoje i u
`faza_2/hdl`, jer `nbody.tcl` traži sve fajlove u jednom direktorijumu `hdl`. Isti su u obe faze,
osim `nbody_accel.vhd`, pa ispravku u zajedničkom modulu treba uneti u oba foldera. Razlike
pokazuje:

    diff -rq faza_1/hdl faza_2/hdl

## faza_1

- `hdl/`: moduli i dati testbenčevi. `nbody_accel` ima tačno zadati interfejs.
- `tb/`: testbenč za svaki modul i vektori izračunati datim modelom.
- `python/`: dati model i notebook, i `make_vectors.py`, koji pravi vektore.
- `Mali izvestaj - faza 1.docx`: dati obrazac, nije popunjen.

Obrada N tela traje N² + 75 taktova.

## faza_2

- `nbody.tcl`: dati skript, pravi osnovni sistem sa jednim lancem i datim omotačem.
- `nbody_integracija.tcl`: isti skript proširen za integraciju: sedam memorija i prošireni
  omotač. Broj lanaca i način prenosa zadaju se na početku skripta.
- `hdl/`: svi moduli. Novi u odnosu na fazu 1 su `nbody_integ_pkg`, `kick_drift_pipeline`,
  `nbody_block_buffer`, `nbody_integrator`, `nbody_sim_controller` i `nbody_memory_manager`, a
  `nbody_accel` je dobio generike `G_P` (broj lanaca) i `G_SYSTOLIC` (način prenosa).
- `hdl_integracija/`: prošireni omotač. Odvojen je jer ima isti naziv kao dati.
- `tb/`: testbenčevi za paralelne lance, integraciju i oba omotača.
- `python/`: dati model, oba notebook-a i `make_vectors.py`.

Jedan račun ubrzanja traje, u oba načina prenosa:

    1 + min(P,N) + ceil(N/P)*N + 73 + (broj aktivnih lanaca u poslednjoj rundi - 1)

## Testovi

Potreban je samo GHDL. U folderu `sim` svake faze:

    python3 run_tests.py            # svi testovi, zbirni rezultat je u rezultati.txt
    python3 run_tests.py lane sqrt  # samo oni čiji naziv sadrži neku od reči

## Šta je provereno

- Svi testovi u GHDL-u, u obe faze, bit po bit prema datom Pajton modelu.
- Ceo sistem faze 2 za N = 512 (K = 1 i 8) i N = 1024 (K = 1), sa 1, 4, 8 i 16 lanaca. To je
  jednokratna provera sintetisane mreže u simulatoru Verilator, jer bi u GHDL-u trajala satima.
- Kašnjenja množača mogu da se povećaju zbog veće frekvencije: menjaju se samo konstante
  `C_LAT_SQUARE`, `C_LAT_R3`, `C_LAT_K` i `C_LAT_C` u `nbody_arch_pkg.vhd`.

## Šta nije provereno

- Vivado i ploča: nema izmerenih resursa ni frekvencije, i ne zna se koliko lanaca staje.
- Oba skripta su probana samo sa zamenom za Vivado komande. Posebno, nije provereno da li Block
  Design prihvata generik tipa boolean. Ako ne prihvati, `nbody_integracija.tcl` staje i ispisuje
  šta treba promeniti.

## Za dogovor sa profesorom

- Integrator troši oko 2N taktova po prolazu, a zadatak (6.2) pominje N. Preko jednog porta ne
  može da se čita i upisuje u istom taktu (tačka 14.1 arhitekture, oznaka PROVERITI).
- Zadatak (6.2) pominje proširenje portova `nbody_accel`. Po arhitekturi (tačka 15.1) integrator je
  poseban modul pored akceleratora, pa je proširen samo omotač.
