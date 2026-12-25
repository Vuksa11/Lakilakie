# VLSI — hardverski akcelerator za simulaciju sistema N tela

**ETF, Projektovanje VLSI sistema (19E043VLSI), projekat 2026/27**  
**Radna arhitektura i projektantske odluke — Nikola Vuksanović**  
**Namena:** jedinstveni kontekst za nastavak projektovanja, implementaciju u VHDL-u, verifikaciju, izveštaj i odbranu projekta.

---

## 0. Kako koristiti ovaj dokument

Ovaj dokument objedinjuje arhitekturu dogovorenu tokom razgovora, razloge za izbore, alternative, predviđene međublokovske interfejse, bit-egzaktni račun i plan realizacije. Nije tvrdnja da je RTL (Register Transfer Level — opis prenosa i obrade podataka između registara) već implementiran, sintetisan ili verifikovan.

Statusi:

- **ZAHTEV** — obavezno prema originalnom Zadatak.pdf i referentnim fajlovima.
- **USVOJENO** — izbor arhitekture iz razgovora.
- **PREDLOG** — konkretizacija interfejsa, latencije ili realizacije, koju treba proveriti prilikom pisanja RTL-a.
- **ALTERNATIVA** — sačuvano za poređenje ili kasniju nadogradnju.
- **PROVERITI** — otvoreno tehničko pitanje ili detalj koji može promeniti realizaciju.

U slučaju neslaganja prioritet je: tekst zadatka, bit-egzaktni Python model, zatim ovaj dokument. Ne menjati proizvoljno format brojeva, algoritam, interfejs postojećeg sistema ili zahtevanu funkcionalnost.

Originalni projekat: projekat_26_27.zip. U njemu su Zadatak.pdf, Mali izvestaj - faza 1.docx, nbody.tcl, hdl/ i python/. Osnovne reference:

- Zadatak.pdf, §1 — fizika, numerička integracija i račun u fiksnom zarezu;
- §2 — kvadratni koren;
- §3 — deljenje;
- §4 — akcelerator;
- §5 — osnovni sistem na PYNQ ploči;
- §6.1 — paralelni procesni lanci;
- §6.2 — hardverska integracija;
- hdl/nbody_pkg.vhd — konstante, širine, pomeraji;
- python/nbody_model.py — bit-egzaktna referenca (accel_hw, integrate_hw, simulate_hw i aritmetičke funkcije).

**Stil projekta:** modularno u svako doba dana. Jednostavno, pravilno, studentski objašnjivo i dovoljno dobro strukturirano za poređenje različitih arhitektura. Ne optimizovati naslepo pre nego što postoji funkcionalna referentna implementacija. Svaka skraćenica i svaki nepoznat signal treba da budu objašnjeni na srpskom pri prvom uvođenju.

## 1. Šta projekat traži i šta radimo u kojoj fazi

| Faza | Obavezan rezultat | Poeni |
|---|---|---:|
| 1 | Sekvencijalni i pajpovani kvadratni koren | 5 |
| 1 | Sekvencijalni i pajpovani delitelj | 3 |
| 1 | Akcelerator sa jednim pajpovanim procesnim lancem, verifikovan simulacijom | 12 |
| 2 | Osnovni sistem na PYNQ ploči (procesor vodi integraciju) | 15 |
| 2 | Paralelni procesni lanci, broadcast i sistolička raspodela | 7 |
| 2 | Integracija vremenskih koraka u hardveru | 8 |
| | **Ukupno** | **50** |

Važna korekcija početne ideje: akcelerator mora već u fazi 1 biti pajpovan, tako da može da prihvati novi par tela na svakom taktu. Faza 2 ne počinje tek pajpovanjem, nego realizacijom osnovnog sistema na FPGA (Field-Programmable Gate Array — programabilna digitalna logika), zatim umnožavanjem procesnih lanaca i prebacivanjem integracije u hardver.

- Faza 1: jedan lanac, odvojeni moduli za SQRT i DIV, proračun ubrzanja.
- Faza 2, osnovno: isti lanac na ploči; Python na ARM procesoru unutar Zynq sistema učitava početne uslove, upravlja akceleratorom i integriše kretanje.
- Faza 2, nadogradnja 1: paralelizacija P lanaca, cilj P=16 ako fizički stane i zadovolji tajming; obavezna poređenja manjih konfiguracija.
- Faza 2, nadogradnja 2: integrator i kontroler celog vremenskog procesa u programabilnoj logici.
- CPU (Central Processing Unit — centralna procesorska jedinica) ne nestaje: njegova uloga se svodi na konfiguraciju, učitavanje/čitanje podataka, pokretanje simulacije, merenja i vizuelizaciju. Ne projektujemo sopstveni procesor.

## 2. Pregled usvojenih odluka

| Tema | Usvojeni pravac | Alternativa / napomena |
|---|---|---|
| Organizacija | Modularna struktura | Ne monolitni VHDL proces |
| Takt | Jedan clk, rising_edge | Bez falling_edge i bez fizičkog delay bloka za takt |
| Vremensko odabiranje | Numerički polukoraci u algoritmu | Nema veze sa polovinom perioda FPGA takta |
| Aritmetika | Fixed-point prema nbody_pkg.vhd | Floating point ne uvoditi |
| SQRT | Digit-by-digit, generički, dve arhitekture, promenljive širine pajpova | Jednaka maksimalna širina u svim stepenima za poređenje |
| DIV | Restoring tip, generički, dve arhitekture | Pokretni ostatak je usvojena ideja, ali §3.2 opisuje pomerani delilac — proveriti dozvolu |
| Procesni lanac | Jedan novi par u svakom taktu, bez stall-a | Sekvencijalni SQRT/DIV služe za posebno poređenje |
| Množenje | Inferovanje standardnog operatora * i DSP resursa | Dodatno ručno razlaganje samo ako neophodno |
| Poravnanje signala | Generički delay_line; valid i metapodaci kroz pajp | Reset svih registara u početnoj verziji (školski pristup) |
| Ciljna tela | Dve lokalne banke ACTIVE/NEXT | Bez dodatnog čitanja između rundi |
| Promena banke | Ping-pong promena selekta, ne fizičko kopiranje | Kopiranje kao alternativa |
| Kontrola banki | Per-lane input manager | Ne unutar aritmetičkog bloka |
| Paralelizacija | P nezavisnih lanaca | Ne deliti SQRT/DIV među lancima |
| Distribucija | Broadcast osnovna arhitektura; sistolička za poređenje | G_SYSTOLIC generik |
| Magistrale | Odvojeni signali i vektori | Ne jedinstven posebno pakovan bus |
| Akumulacija | Po dva klasična 48-bitna akumulatora u lancu | Interleaved akumulatori ako kritična putanja zahteva |
| Zaokruživanje izlaza | Lokalni formatter u svakom lancu | Centralni formatter za poređenje, širi izlazni bafer |
| Upis rezultata | Slot po lancu + prioritetna arbitraža | FIFO (First In First Out — red čekanja) kao alternativa |
| Integrator | Poseban modul, Kick–Drift–Kick kao odvojeni prolazi | Spajanje prolaza za poređenje |
| Memorija integratora | Rad po blokovima, za početak 16 tela | Optimizacije broja portova / ciklusa uslovne |
| Nadzor celog sistema | Poseban nbody_sim_controller | Integrator kao glavni kontroler ostaje alternativa |
| Vlasništvo nad memorijom | Memory manager, jasno vlasništvo nad portom B | Ne koristiti CPU port A bez potvrde |
| Parametri | N i P odvojeni; generici gde smislena promenljivost | P=16 je cilj, ne garancija |
| Implementacija | VHDL-93, osnovni sistem prvo | Dodatne optimizacije posle funkcionalne provere |

## 3. Fizički i numerički model

Za telo i računamo gravitaciono ubrzanje usled svih tela j. Gravitaciona konstanta G je već uračunata u ulaznu masu M prema zadatom interfejsu; u računu akceleratora nema dodatnog množenja sa G.

- dx = x_j - x_i, dy = y_j - y_i
- r2 = dx² + dy² + eps²
- r = sqrt(r2)
- r3 = r2 · r
- inv = 1/r3
- k = m_j · inv
- cx = k · dx, cy = k · dy
- ax_i = suma(cx), ay_i = suma(cy)

Sopstvenu masu m_i ne množimo jer se u izrazu za ubrzanje poništi. Samopar i=j može da prođe kroz isti lanac; dx=dy=0, doprinos je nula. Time imamo pravilnu petlju sa N² parova umesto dodatne kontrole za preskakanje samoparova. Nije potrebno preskakati ni telo sa masom nula: njegov doprinos drugima je nula, a kao cilj i dalje može da ima ubrzanje, u skladu sa modelom.

### 3.1 Pola periode — šta je korisnik pitao

Ne računamo na rastućoj i opadajućoj ivici digitalnog takta. Numerički algoritam Leapfrog/Kick–Drift–Kick koristi fizičko simulirano vreme t, korak dt i polukorak dt/2. Takt FPGA je samo sredstvo kojim izvršavamo račun.

U hardveru dt=2^-9, dt/2=2^-10. To su brojčani faktori realizovani pomeranjem bitova i zaokruživanjem, a ne dodatnim satom ili odloženom ivicom takta. Python osnovnog sistema može koristiti vrednost navedenu u njegovom modelu (npr. 0,002); hardverska nadogradnja mora da prati integrate_hw.

- Kick 1: v(t+dt/2) = v(t) + a(t)·dt/2.
- Drift: x(t+dt) = x(t) + v(t+dt/2)·dt.
- Račun novog a(t+dt) za sva tela.
- Kick 2: v(t+dt) = v(t+dt/2) + a(t+dt)·dt/2.

FSM (Finite State Machine — mašina konačnih stanja) upravlja koracima i dozvolama upisa; podaci su predstavljeni odbircima numeričkog vremena. Delay_line je odlaganje podataka kroz registre, ne fizička linija za kašnjenje taktnog signala. Svi blokovi koriste rising_edge(clk).

### 3.2 Širine iz nbody_pkg.vhd

Oznaka QI.F opisuje ukupan raspored celobrojnog i razlomljenog dela prema konvenciji zadatka; kod signed veličina znak je uključen u ukupnu širinu.

| Veličina | Format | Širina | Tip |
|---|---|---:|---|
| X, Y | Q2.16 | 18 | signed |
| DX, DY | Q3.16 | 19 | signed |
| M | Q0.24 | 24 | unsigned |
| R2, EPS2 | Q6.24 | 30 | unsigned |
| R | Q3.20 | 23 | unsigned |
| R3 | Q8.24 | 32 | unsigned |
| INV | Q16.16 | 32 | unsigned |
| Kcoef | Q16.20 | 36 | unsigned |
| CX, CY, ACCX, ACCY | Q24.24 | 48 | signed |
| AX, AY | Q12.20 | 32 | signed |
| VX, VY | Q8.24 | 32 | signed |

Kcoef je koeficijent doprinosa jednog para, a Kstep je broj vremenskih koraka — ne mešati.

Definicija bit-egzaktnih operacija, za celobrojne reprezentacije:

~~~text
DX = XJ - XI                         # sign-extend oba operanda na 19
DY = YJ - YI
R2 = ((DX*DX + DY*DY) >> 8) + EPS2   # odsecanje posle sabiranja
R  = isqrt(R2 << 16)                 # sqrt, odsecanje
R3 = (R2 * R) >> 20                 # odsecanje
INV = min(floor(2^40 / R3), 2^32-1) # za R3=0: 0xFFFFFFFF
Kcoef = (M * INV + 2^19) >> 20
CX = (signed(Kcoef) * DX + 2^11) >> 12
CY = (signed(Kcoef) * DY + 2^11) >> 12
ACCX = sum(CX)                      # 48 bita, bez međuzasićenja
ACCY = sum(CY)
AX = sat_signed32((ACCX + 8) >> 4)
AY = sat_signed32((ACCY + 8) >> 4)
~~~

Obavezne napomene:

- Za signed(Kcoef) prvo proširiti unsigned 36-bitni K nultim znakovnim bitom na 37 bita. Direktni cast na signed(36) može pogrešno protumačiti najviši bit.
- DX/DY kvadrati 19×19 daju 38 bita; njihov zbir treba računati dovoljno široko pre pomeranja. Kvadrate tretirati kao nenegativne vrednosti. R2 se odseca na zadatu širinu tek posle pravilnog računa.
- R2×R: 30×23 = 53 bita, >>20, zatim zadata izlazna širina. M×INV: 24×32 = 56 bita, uz dovoljan guard bit za zaokruživanje. Kcoef×DX/DY: signed 37×19, širok proizvod pre dodavanja i pomeranja.
- Za R3<=256 količnik je prevelik ili je deljenje nulom; INV saturirati na sve jedinice. R3=257 i susedne vrednosti su korisni granični testovi.
- Za negativne vrednosti koristiti aritmetički pomeraj. Zaokruživanje referentnog modela je floor((v+2^(s-1))/2^s), tj. kod tačne polovine prema +beskonačnosti. Nije simetrično od nule.
- Dodavanje konstante za zaokruživanje mora biti u dovoljno širokom tipu, ne nakon resize-a koji bi odbacio potrebne bitove.
- Izlaz A saturirati na [-2^31, 2^31-1]. Ne saturirati svaki delimični doprinos ili svaki zbir ako model to ne zahteva.
- Širine R2/R3 i zbirni opseg projektovani su prema fizičkom opsegu iz §4.3 (tipično eps=0,03); EPS2 kao proizvoljna maksimalna 30-bitna vrednost može izaći van pretpostavljenog fizičkog opsega. Testirati validne parametre i dokumentovati granice, ne uvoditi proizvoljno zasićenje međurezultata. Na svim aritmetičkim granicama koristiti konstante iz nbody_pkg.vhd i proveriti nbody_model.py. Ne koristiti integer za široke proizvode, nego numeric_std signed/unsigned.

## 4. Glavni crtež arhitekture

### 4.1 Faza 1 i osnovna faza 2 — sistem sa procesorom

~~~text
            PS (Processing System) / ARM
        +-----------------------------------+
        | Python / Jupyter / kontrola       |
        | početni uslovi, integracija, prikaz|
        +-----------------+-----------------+
                          | AXI / GPIO / BRAM port A
                          v
 +-------------------------------------------------------------+
 | PL (Programmable Logic)                                     |
 |                                                             |
 | X RAM      Y RAM      M RAM      AX RAM      AY RAM          |
 |   |          |          |           ^           ^           |
 |   +----------+----------+           |           |           |
 |              | port B               | port B    |           |
 |              v                      |           |           |
 |   +--------------------+            |           |           |
 |   | nbody_controller   |            |           |           |
 |   | adrese / tagovi    |            |           |           |
 |   +---------+----------+            |           |           |
 |             v                       |           |           |
 |   [nbody_read_delay]                |           |           |
 |             v                       |           |           |
 |   [nbody_distributor, P=1]          |           |           |
 |             v                       |           |           |
 |   [nbody_input_manager]             |           |           |
 |       ACTIVE / NEXT                 |           |           |
 |             v                       |           |           |
 |   [nbody_lane]                      |           |           |
 |    distance -> sqrt/div ->          |           |           |
 |    contribution -> acc -> format   |           |           |
 |             v                       |           |           |
 |   [nbody_output_manager] -----------+-----------+           |
 |       write address/en                                      |
 +-------------------------------------------------------------+
~~~

CPU i PL komuniciraju standardnim projektom zasnovanim na AXI (Advanced eXtensible Interface — interfejs za pristup perifernim i memorijskim blokovima), GPIO (General-Purpose Input/Output — kontrolni/statusni registri) i BRAM (Block Random Access Memory — blokovska memorija na FPGA).

Faza 1 koristi simulacioni RAM i testbench; ARM/Python i fizička ploča tek u osnovnom delu faze 2. Modularni unutrašnji dizajn može imati G_P=1 i isti oblik kao budući P-lane akcelerator.

### 4.2 Faza 2 — P paralelnih lanaca

~~~text
                     X/Y/M RAM, port B
                             |
                adresa j, body X/Y/M
                             |
                   nbody_read_delay
                             |
                   nbody_distributor
             +---------------+----------------+
             |               |                |
             v               v                v
           Input 0         Input 1        Input P-1
         Active/Next     Active/Next      Active/Next
             | i0,j          | i1,j           | iP-1,j
             v               v                v
          Lane 0           Lane 1          Lane P-1
         dist/sqrt/       dist/sqrt/       dist/sqrt/
         div/mul/acc      div/mul/acc      div/mul/acc
             |               |                |
          slot 0          slot 1          slot P-1
             +---------------+----------------+
                        Output manager
                     priority arbitration
                       addr, AX, AY, WE
                             |
                        AX/Y RAM port B

         nbody_controller: generiše redosled, oznake i broji upise.
~~~

Memorija se ne umnožava P puta: u jednom taktu čitamo telo j (X/Y/M paralelno iz različitih memorija) i isti j služi svim lancima. Svaki lane ima svoj cilj i. AX i AY se upisuju istovremeno na istu adresu u odvojene memorije.

### 4.3 Konačna nadogradnja — integrator u hardveru

~~~text
      CPU / Python / AXI registri
      start, mode, Kstep, N, eps2
                  |
                  v
       [nbody_sim_controller]
           |           |
    start_accel     start_integrator / pass_mode
           |           |
           v           v
      [nbody_accel] [nbody_integrator]
       P lanes         block buffer
           |           |
           +-----+-----+
                 |
       [nbody_memory_manager]
           vlasništvo port B
                 |
      +----------+-------------------------------+
      | X RAM | Y RAM | M RAM | AX RAM | AY RAM |
      | VX RAM       | VY RAM                  |
      +----------------------------------------+
                 ^
                 |
              port A
            CPU (u mirovanju)

      Sequencer: inicijalno ubrzanje -> Kick1 -> Drift ->
                 novo ubrzanje -> Kick2 -> ponovi Kstep.
~~~

Acceleration-only mod zadržava originalni način rada. U simulator modu CPU ne ulazi u svaki vremenski korak.

## 5. Kvadratni koren — generički SQRT

**ZAHTEV:** jedna entity sqrt, dve VHDL arhitekture: Behavioral_sqrt_seq, Behavioral_sqrt_pipelined. Generici G_IN_BW, G_OUT_BW, G_OUT_FRAC (natural), portovi clk, reset, d_in, valid_in, d_out, valid_out prema §2. d_in je vektor G_IN_BW bita, d_out G_OUT_BW bita. Niter=ceil(G_IN_BW/2)+G_OUT_FRAC; pajpovana latencija mora biti tačno Niter. Testbench i skripta očekuju konkretna imena, ne duplirati entity u dva fajla.

Za akcelerator ulaz 30 bita, izlaz 23 bita, dodatna preciznost 8 bita. Rezultat je floor(sqrt(unsigned ulaz * 2^16)). Algoritam radi sa parovima bitova.

### 5.1 Algoritam po ciframa

Neka je D prošireni radikand, sa nulama uz MSB ako širina nije parna i 2·F dodatnih nula uz LSB. MSB (Most Significant Bit) je najviši, a LSB (Least Significant Bit) najniži bit. Prolazi se od najvišeg para bitova.

~~~text
root = 0
rem = 0
for each pair, from most significant to least significant:
    rem_tmp = (rem << 2) | pair
    trial   = (root << 2) | 1
    if rem_tmp >= trial:
        rem  = rem_tmp - trial
        root = (root << 1) | 1
    else:
        rem  = rem_tmp
        root = root << 1
~~~

Ako se obradi k cifara korena, root je k-bitni, a ostatak je najviše 2·root, staje u k+1 bita. Sledeći privremeni ostatak može biti k+3 bita kada je k broj već završenih cifara; odnosno, za stepen koji proizvodi k-ti bit: ulazni ostatak ima k bita, rem_tmp k+2. Trial i razlika moraju biti prošireni radi pouzdane provere pozajmice. Ne odbaciti MSB pre poređenja. Sa odgovarajućom dodatnom širinom jedno oduzimanje i borrow (pozajmica pri oduzimanju) mogu dati odluku i razliku.

### 5.2 Sekvencijalni i pajpovani oblik

- Sekvencijalni: jedan ponovo upotrebljavan aritmetički blok, brojač, registri preostalog ulaza, root i rem. Novi ulaz tek kada je prethodna operacija završena; precizno definisati dozvolu valid_in u testu.
- Pajpovani: svaki bit rezultata ima svoj stepen, stepeni rade paralelno na različitim operandima. Svaki takt novi ulaz, svaki takt rezultat nakon inicijalne latencije.
- Za 30/23/8 ima ceil(30/2)+8 = 23 iteracije. U osnovnoj pajpovanoj realizaciji 23 stepena, bez namerno dodatnog izlaznog registra.
- Usvojena optimizacija: različita širina po stepenu (root raste od 1 do 23 bita). Remainder takođe raste prema matematičkoj granici. Sa konstantno širokim root registrom teorijski 23×23 = 529 bitova, sa rastućom širinom zbir 1+...+23 = 276 bitova. Ovo nije izmerena razlika FF (Flip-Flop — bistabilni memorijski element); sintetizator može eliminisati poznate nule.
- Pomeranje za fiksni broj bitova realizuje se povezivanjem, ne univerzalnim pomeračem kada nije potreban.
- Čuvati valid kroz isti broj stepena; reset postavlja valid na 0. Broj izlaznih bitova i broj iteracija za druge generike moraju slediti tekst zadatka.

Nemoj automatski stavljati 64 stepena u SQRT zato što N=64 ili ima 16 procesnih lanaca. Broj tela određuje broj operacija; broj stepena aritmetičkog bloka određuje algoritam i preciznost. P je koliko istih blokova instanciramo.

## 6. Delitelj — generički DIV

**ZAHTEV:** jedna entity div, Behavioral_div_seq i Behavioral_div_pipelined, clk/reset/valid_in/valid_out, dividend/divisor/quotient, G_DIVIDEND_BW, G_DIVISOR_BW, G_QUOT_BW. Akcelerator: 41/32/32, deljenik je 2^40. Deljenje nulom vrati sve jedinice.

### 6.1 Algoritam iz zadatka (pomerani delilac)

~~~text
r = dividend
q = 0
for k from G_QUOT_BW-1 downto 0:
    trial = divisor << k
    if r >= trial:
        r = r - trial
        q[k] = 1
~~~

Odgovara §3.2 i referentnoj divide() funkciji. Za korektan nenulti količnik u zadatoj širini važi dividend < divisor * 2^G_QUOT_BW. Trial treba napraviti sa dovoljnom širinom da se pomeraj ne odseče. Delilac nula je poseban deterministički slučaj sa istom definisanom latencijom.

### 6.2 Ideja iz diskusije: pomerani parcijalni ostatak

**USVOJENA IDEJA ZA OPTIMIZACIJU, USLOVNA ZA ZVANIČNU PREDAJU.** Umesto velikog pomeranog delioca kroz sve stepene može se držati manji parcijalni ostatak i konstantan delilac, u binarnom restoring deljenju:

~~~text
r = upper dividend bits above the Q low positions
# for a representable quotient and nonzero d: r < d
for next_bit in Q lower bits of dividend, from MSB to LSB:
    r_tmp = (r << 1) | next_bit
    if r_tmp >= d:
        r = r_tmp-d
        append 1 to quotient
    else:
        r = r_tmp
        append 0 to quotient
~~~

Za 41/32/32 početno je 9 viših bitova deljenika. Ako je ulaz uži od Q, dopuniti nule. Kod diva sa d!=0 i početnim r<d, svaki završen ostatak ima širinu delioca, privremeni D+1. Poređenje/oduzimanje treba ispravno označiti dodatnim bitom. Prekoračenje količnika uočava se u početnom uslovu; ponašanje generičke entity van zadatog opsega kvocijenta mora biti dokumentovano, ne menjati očekivanje referentnih testova.

**PROVERITI:** §3.2 eksplicitno propisuje pomerani delilac. Pokretni ostatak je matematički ekvivalentan unutar važećeg opsega, ali nije isti opis hardvera. Za ocenjivanu verziju koristiti propisani algoritam ili unapred dobiti potvrdu nastavnika da je alternativa prihvatljiva. Alternativu zadržati radi merenja resursa i Fmax. Ne predstavljati je kao već odobrenu.

### 6.3 Mikroarhitektura

- Sekvencijalna arhitektura: Q iteracija pomoću jednog oduzimača/poređenja.
- Pajpovana arhitektura: Q = 32 stepena kod akceleratora, II=1. II (Initiation Interval — broj taktova između prihvatanja dva uzastopna ulaza), a ne ukupna latencija.
- Iako je deljenik akceleratora konstanta, generički DIV treba da radi i za druge vrednosti. Fiksna instanca sa 2^40 dozvoljava sintetizatoru uklanjanje nekih konstanti.
- R3 <= 256 detektovati kao saturacioni slučaj recipročnog bloka; može se proslediti bezopasan operand delitelju i birač na izlazu, ali saturation flag prolazi kroz istu latenciju. R3=0 takođe vraća 0xFFFFFFFF. Ne skraćivati pajp samo za ove slučajeve.
- SQRT i DIV se ne dele između P lanaca u usvojenoj arhitekturi; inače II celog sistema više ne bi bio P doprinosa po taktu bez dodatne paralelizacije.

## 7. Arhitektura jednog procesnog lanca

Svaki lane prima koordinate xi, yi i xj, yj, masu mj, eps2 i metapodatke. Vraća završno ubrzanje i adresu cilja. Lane ne zna kako radi RAM niti bira svoju banku ciljnih tela.

~~~text
xi,yi xj,yj        Mj                   metadata
   |                |                      |
[delta]             |                      |
   |                |                      |
[square x,y]        |                      |
   |                |                      |
[sum, shift, eps2]--+---- R2 delay --------|-----+
   |                |                      |     |
   +->[SQRT]---- R -+----------------------|--->[R2*R, shift]
                    |                      |        |
                    |                      |     [DIV 2^40/R3]
                    |                      |        |
                    +------ M delay -------|------>[M*INV, round]
                                           |        |
DX/DY ---------------------- long delay ---|------>[K*DX,K*DY]
                                           |        |
                                first/last/index ->[ACCX, ACCY]
                                                    |
                                                 [FORMAT]
                                                    |
                                             AX/AY/index/valid
~~~

Mikroarhitektura za početak — **procena**, ne zaključan timing rezultat. Cilj: jedan novi par/takt, razumno kratka kombinaciona putanja između registara.

| Stepen | Operacija | Latencija (taktovi) | Kumulativno |
|---|---|---:|---:|
| S1 | DX, DY | 1 | 1 |
| S2 | DX², DY² (pajpovani proizvodi) | 2 | 3 |
| S3 | Zbir, shift, EPS2 | 1 | 4 |
| S4 | SQRT, 30/23/8 | 23 | 27 |
| S5 | R2×R i shift | 2 | 29 |
| S6 | DIV, 41/32/32 | 32 | 61 |
| S7 | M×INV, round | 2 | 63 |
| S8 | Kcoef×DX i Kcoef×DY, round | 2 | 65 |
| S9 | Akumulacija X/Y | 1 | 66 |
| S10 | Zaokruživanje i saturacija | 1 | 67 |

Navedena latencija 67 odnosi se na prihvaćen par u lane-u do izlaza formatiranog rezultata za LAST, bez RAM-a, distribucije i upisnih bafera. Dodatni registri u instancama menjaju stvarne brojke; na RTL-u napraviti jedinstven izvor konstanti latencije i potvrditi testbench-om.

Množenja: ukupno šest logičkih proizvoda po lane-u (dva kvadrata, R2×R, M×INV, dva u izračunavanju CX/CY). DSP (Digital Signal Processing block — namenski aritmetički resurs FPGA) se inferuje iz operatora *, pa proveriti mapiranje u Vivado izveštaju. Širok proizvod može zauzeti više DSP blokova. P=16 zato ne znači samo 96 fizičkih DSP blokova niti se može unapred garantovati da staje.

### 7.1 Poravnanje podataka

Pajp se ne zaustavlja između parova. Svakog takta kroz registre napreduju i valid i podaci. Ako valid=0, vrednost je nevažna, a akumulator ne sme da je upotrebi.

| Signal | Polazni trenutak | Potreban trenutak | Delay |
|---|---:|---:|---:|
| R2, bypass unutar reciprocal_pipeline | t4 | t27 | 23 |
| Mj | t0 | t61 | 61 |
| DX/DY iz S1 | t1 | t63 | 62 |
| DX/DY iz distance_pipeline (već poravnat na t4) | t4 | t61 pa interno još 2 | 57 + 2 |
| FIRST/LAST/target_index | t0 | t65 (ulaz akumulatora) | 65 |
| Sum index i valid | t66 | t67 | 1 |

Dve stavke za DX/DY opisuju istu putanju iz različitih granica modula, ne dva dodatna delay-a. Širine i kašnjenja održavati na jednom mestu. R2 i koordinatne razlike izlaze iz distance_pipeline zajedno.

Metapodaci:

- pair_valid: da li par sadrži stvarnu računsku operaciju;
- pair_first: prvi doprinos j=0 za konkretno target telo;
- pair_last: poslednji doprinos j=N-1;
- target_index: adresa tela i.

Na rezultatima koristiti tag koji putuje kroz lanac, a ne trenutni kontrolerski i_base. Kontroler već može da obrađuje sasvim druga tela dok rezultat prethodnih izlazi. Ne mešati vreme slanja memorijske adrese, vreme pristizanja RAM podataka i vreme prihvatanja u aritmetičkom lancu.

### 7.2 Generički delay_line

PREDLOG entity delay_line: generici G_WIDTH (positive), G_DELAY (natural); portovi clk, reset, d_in, d_out. G_DELAY=0 je direktna žica. Za G_DELAY>0 niz registara sa svakim rising_edge.

Usvojeno školsko rešenje: reset svih registara, uključujući i podatke. To daje preglednije talasne oblike. Alternativa za optimizaciju resursa i inferenciju SRL (Shift Register LUT — pomerački registar implementiran u LUT-u): resetuje se samo valid, a data se smatra don't-care kada valid=0. Meriti pre promene, ne menjati funkcionalnost.

### 7.3 Akumulacija i izlaz

Dva lokalna 48-bitna signed registra ACCX, ACCY po lane-u. Nema zajedničkog akumulatora za više lanaca.

~~~text
if valid:
    if first: new_sum = contribution
    else:     new_sum = previous_sum + contribution
    ACC = new_sum
    if last:
        result = new_sum
        result_index = target_index
        sum_valid = 1
~~~

N=1: FIRST i LAST su istovremeno 1 i rezultat je baš taj doprinos. LAST mora da koristi novi zbir, ne staru vrednost VHDL signala pre ažuriranja. Invalid takt ne menja zbir. Rezultat se prosleđuje lokalnom formatter-u (S10) sa tagom i valid, koji vrši >>4 uz zaokruživanje i saturaciju u signed32.

Klasičan akumulator je jasan i dovoljan ako sabirač zadovoljava takt. Za razliku od feed-forward pipeline-a, obični feedback akumulator ne može proizvoljno biti podeljen na 2 takta uz zadržavanje II=1. Ako postane kritičan, mogu se analizirati nezavisni parcijalni akumulatori (interleaving) i završna redukcija, uz proveru ekvivalentnosti i dodatne kontrole.

Lokalni formatter je usvojeni izbor: svi rezultati u izlaznom menadžeru već imaju 2×32 bita. Centralni formatter bi potencijalno uštedeo logiku jer je samo jedan upis/takt, ali zahteva čuvanje dva 48-bitna zbira po slotu. Sačuvati kao opciju merenja, ne kao početnu realizaciju.

## 8. Raspored obrade i adresiranje unutar lanaca

N je broj tela, P je broj paralelnih procesnih lanaca, p je indeks lanca od 0 do P-1. G_ADDR_BW=10 u zadatom sistemu omogućava adrese 0..1023. Broj tela mora imati 11 bita, jer mora predstavljati i 1024.

Petlje:

~~~text
for i_base = 0, P, 2P, ... while i_base < N:
    for j = 0 .. N-1:
        read X[j], Y[j], M[j] from RAM port B
        for p = 0 .. P-1 in parallel:
            i = i_base + p
            if i < N:
                lane[p] processes pair (i,j)
~~~

Podaci tela i su lokalno sačuvani, j je telo koje dobija svaki lane. Adresa i se ne menja usred runde. Nije potrebno da svaka jedinica sama izdaje RAM adresu. Adresa j je jedinstvena, a adresa i prati rezultat kao metapodatak.

N=5, P=3:

| Runda | i_base | Lane 0 cilj | Lane 1 cilj | Lane 2 cilj | j |
|---|---:|---|---|---|---|
| 0 | 0 | 0 | 1 | 2 | 0,1,2,3,4 |
| 1 | 3 | 3 | 4 | nevažeći | 0,1,2,3,4 |

U drugoj rundi lane 2 ne aktivira pair_valid niti rezultat. I ako N<P, važi ista logika; prvih N lane-ova je aktivno. Sabiranje i_base + P + p raditi dovoljno široko da nema wrap-around pre poređenja sa N. Ako p/P nisu ograničeni na širinu adrese, izračunati dovoljno širok međurezultat.

## 9. Double buffering ciljnih tela — ACTIVE/NEXT

Bez optimizacije, pre svake runde treba učitati P novih ciljnih tela i usporiti sistem. Usvojeno: na početku samo jednom učitamo min(P,N) ciljnih tela, a tokom bilo koje runde već prolaze sva tela j, pa preuzimamo ciljeve sledeće runde iz tog istog niza.

~~~text
              broadcast / systolic body_j
                       |
                       v
   +---------------------------------------------+
   | per-lane nbody_input_manager, lane p        |
   |                                             |
   |   capture NEXT if j == i_base + P + p       |
   |            |                                |
   |            v                                |
   |    bank0: X,Y,valid       bank1: X,Y,valid  |
   |            |                    |           |
   |            +-------- mux -------+           |
   |                  active_select              |
   |             switch on local last            |
   +------------------------+--------------------+
                            |
                     xi,yi for lane
~~~

- Fizički dve banke po lane-u sa koordinatama cilja, po 36 bita.
- Valid za svaku banku + active_select kao minimalno još 3 bita: 75 bita/lane bez eventualnih dodatnih tagova/registracije. Za 16 lane-ova to je približno 1200 bitova osnovnih registara, ne precizan Vivado izveštaj.
- Telo i ne zahteva svoju masu.
- Pri ulaznom paketu za početno učitavanje (load_target=1), lane p prepoznaje adresu odgovarajućeg cilja i upisuje ACTIVE.
- U STREAM rundi ACTIVE se koristi za sve parove, a NEXT se dopunjava kada body_index == i_base + P + p i kada je taj indeks < N.
- Na prihvatanju lokalnog poslednjeg paketa j=N-1 promeni se pointer banke; banka koja je do tada bila NEXT postaje ACTIVE. Stara ACTIVE postaje NEXT i njen valid se očisti za novu ulogu.
- Ovo nije čekanje da poslednji rezultat prođe sve aritmetičke stepene. Menjamo cilj kad je poslednji par stare runde *prihvaćen u lane*. Stare xi, yi već su sadržane u obračunu i teku kroz pajp.
- Ako je telo sledeće runde baš poslednji j, upis NEXT i promena banke mogu da se dogode na istoj ivici: garantovati prioritet signala i novi valid, ne izgubiti novoučitanu vrednost.
- Ne menjati selektor svim lane-ovima na osnovu globalnog LAST iz kontrolera kod sistoličke distribucije. Lane p dobija svoj LAST p taktova kasnije.
- Ako nema sledeće runde, NEXT ostaje invalid. Za parcijalnu poslednju rundu nepripadajući lane-ovi ne proizvode upis.

Zašto B (ping-pong) umesto A (kopiranje): pointer bira fizičku banku bez fizičkog prenosa kompletnog 36-bitnog sadržaja između banki u prelaznom taktu. Time se izbegava logika copy pri zameni, a sinhroni mux je jasan. Cena je selekcija banke na čitanju i upisu. A je legitimna alternativa ako merenje pokaže bolji timing; ne tvrditi da je B uvek manji ili brži.

### 9.1 Primer tajminga

Za N=5, P=3, j=3 učitava sledeći cilj lane 0 (i=3), j=4 sledeći cilj lane 1 (i=4). Lane 2 ima next_index=5, invalid. Posle lokalnog LAST banke se zamene i sledeći j=0 odmah ulazi u novu rundu sa odgovarajućim ciljevima.

Za P=1 ovo je isti princip, samo i_base raste za 1. Nema pauze između rundi i nije potrebno drenirati pajp posle svakog tela. To je važno za N malog ili uporedivog sa ukupnom latencijom.

## 10. Broadcast i sistolička distribucija

### 10.1 A — broadcast (usvojen kao početni dizajn)

~~~text
RAM -> R -> +-> lane 0 input manager
             +-> lane 1 input manager
             +-> lane 2 input manager
             ...
             +-> lane P-1 input manager
~~~

Prednosti: svi lane-ovi vide isto j u istom taktu; jednostavno za verifikaciju i odbranu, jedan registrovani izvor. Mana: fan-out (broj odredišta koja jedan signal pogoni) i duge fizičke veze mogu ograničiti učestanost kad P raste. Paralelni rezultati nastaju istovremeno, pa su potrebni izlazni slotovi.

### 10.2 B — sistolički prenos (obavezno za poređenje)

~~~text
RAM -> R0 -> R1 -> R2 -> ... -> R(P-1)
        |     |     |              |
       L0    L1    L2           L(P-1)
~~~

Sistolički (systolic) znači da se podaci pomeraju susednim registrima u ritmu takta, kao kroz lanac. Svaki registar direktno hrani svoj lane i naredni registar. Lane 1 dobija isto telo jedan takt posle lane 0, lane 2 dva takta itd. Lane-ovi ipak obrađuju po jedan par po taktu kada su popunjeni.

Primer N=5, P=3, relativni takt od prvog j na L0:

~~~text
takt       0 1 2 3 4 5 6 7 8 9 10 11
lane 0     0 1 2 3 4 0 1 2 3 4  -  -
lane 1     - 0 1 2 3 4 0 1 2 3  4  -
lane 2     - - 0 1 2 3 4 0 1 2  3  4
~~~

U poslednjoj rundi lane 2 ne računa stvarno telo; paketi i dalje fizički teku. Lokalni FIRST/LAST i round_base idu istom putanjom kao X/Y/M. Upisi izlaze sa pomakom p taktova, pa se u idealnom sistoličkom slučaju jedan rezultat pojavljuje po taktu. Nema sudara među uzastopnim rundama jer za više rundi važi P<=N; za N<P postoji samo jedna parcijalna runda.

Prednosti: lokalnije veze i mali fan-out izlaza registara, potencijalno veći Fmax (maksimalna radna učestanost). Cena: P-1 dodatnih taktova kroz najudaljeniji lane i veći broj registara, kontrola mora da bude lokalno poravnata. Fmax se meri, ne pretpostavlja.

### 10.3 Izbor distribucije i magistrale

G_SYSTOLIC : boolean, compile-time generik. Isti lane, manageri i kontroler u oba režima. G_P=1 daje prirodno funkcionalno ekvivalentne varijante.

Usvojene odvojene magistrale umesto ručno spakovanog heterogenog paketa: body_x, body_y, body_m, body_index, round_base, body_valid, load_target, round_first, round_last; N i EPS2 stabilni tokom operacije. Ovo je čitljivije i školski preglednije. Za VHDL-93 i izlaze prema P lane-ova koristiti odvojene spljoštene vektore po vrsti signala sa jasnim isečkom p*WIDTH + WIDTH-1 downto p*WIDTH.

U logičkom smislu jedan paket za G_ADDR_BW=10 nosi 18+18+24+10+10+4=84 bita. Za broadcast jedan R, a za sistolički niz P registrovanih paketa; ne znači da treba praviti jedan kombinovani bus. U početnom predlogu R0 uvodi jedan takt distribucije u oba slučaja, pa lane p u sistoličkom režimu ima još p taktova. Po potrebi element se formalno može spojiti sa RAM izlaznim registrom, ali izmeriti stvarnu latenciju.

## 11. RAM, adresiranje i glavna FSM akceleratora

RAM (Random Access Memory — memorija sa direktnim pristupom) u početnom sistemu ima 1024 reči po 32 bita, odvojeno za x, y, m, ax, ay. To je logički 5×4096=20 KiB, ne nužno isto fizičko BRAM zauzeće. Hardverska integracija dodaje vx/vy (7×4096=28 KiB). Zadržati početni memory layout i imena kontrolera.

- Port A služi ARM procesoru preko AXI BRAM kontrolera.
- Port B koristi akcelerator, za početak samo čita X/Y/M i upisuje AX/AY.
- Sve ulazne memorije imaju istu adresu i zajedničku dozvolu čitanja u accelerator-only režimu.
- Latencija čitanja = 2 takta prema zadatom wrapper-u. rd_en mora ostati aktivan u oba takta, zato se RD_EN ne poistovećuje samo sa jednokratnim request_valid.
- request_valid označava stvarno emitovan zahtev čitanja; dva takta kasnije se generiše body_valid uz ispravne metapodatke. Na kraju toka zadržati rd_en koliko je potrebno za poslednji izlazni registar bez generisanja lažnih paketa.
- Upis AX i AY koristi wr_addr, wr_en i dve vrednosti istovremeno; rezultat je upisan tek na odgovarajućoj ivici sa aktivnim wr_en.
- X/Y u memoriji su 32-bitne vrednosti proširene znakom iz 18 bita, M je 24-bitna unsigned vrednost, AX/AY 32-bitne. U wrapper-u paziti na fizičko byte adresiranje kontrolera (indeks reči ×4).
- Ne dozvoliti CPU-u da menja početne uslove ili čita nekonzistentan snimak dok accelerator busy=1.

### 11.1 FSM akceleratora (predlog stanja)

~~~text
 IDLE -- rising START --> INIT --> LOAD --> STREAM --> DRAIN --> DONE
   ^                       |         |        |                    |
   |                       |         |        |        last write  |
   |                       |         |        +---- next round ----+
   +------------------------ new eligible START / reset -----------+
~~~

Tačno značenje:
- IDLE: nema posla, čeka se rising START.
- INIT: reset lokalnih valid oznaka, akumulatora/slotova i brojača po potrebi; latching N, EPS2, itd.
- LOAD: učitaj prvih min(P,N) ciljnih tela kroz istu memorijsku/distributersku putanju. Paketi load_target i STREAM moraju ići u pravilnom redosledu. U sistoličkoj realizaciji ne treba čekati da poslednji lane globalno završi LOAD ako lokalni redosled paketa garantuje da njegov ACTIVE postoji pre prvog para.
- STREAM: izdavanje adresa j=0..N-1 u svakoj rundi na svakom taktu; first (j=0), last (j=N-1). i_base povećati P, j vratiti na 0. Bez pauze između rundi.
- DRAIN: nema novih valid zahteva, ali memorijski izlaz, distributor, lane-ovi i output manager završavaju preostali posao. Broji upise.
- DONE: posle N stvarno upisanih AX/AY rezultata; busy=0, done=1. Done ostaje 1 do sledećeg prihvaćenog starta ili reseta.

FSM ne prolazi posebno kroz SQRT i DIV za svaki par. To bi uništilo streaming. Njena uloga je redosled adresa, tagovi, životni ciklus posla i brojači.

Zadata entity ima start na rastuću ivicu, busy nivo i sticky done (ostaje postavljen). Ignorisati ili definisano odbiti start dok je busy. Brojač cycles meri od prihvatanja start do završetka poslednjeg upisa prema ugovoru testbench-a. Ne završiti na poslednjoj izdatoj adresi ili poslednjem pair_valid.

write_commit je događaj stvarnog upisa rezultata u RAM, po jedan za kompletan AX/AY. Brojač write_count treba da podržava N=1024. Pre izlaska u DONE proveriti da je write_count + trenutni write_commit == N, ne jedan takt prerano.

## 12. Izlazni bafer i arbitraža

Problem: imamo P lane-ova, a samo jedan upisni port AX i jedan AY (isti indeks). U broadcast režimu P lane-ova završava istovremeno. Rešenje je po jedan slot za svaki lane sa rezultatom:

~~~text
 lane 0 -> [valid, i, AX, AY] --\
 lane 1 -> [valid, i, AX, AY] ---+--> priority encoder --> RAM
 ...                           /
 lane P-1 -> [valid, i, AX, AY]
~~~

- Slot sadrži AX32 + AY32 + index10 + valid1 = 75 bita; P=16 daje 1200 logičkih bitova.
- U svakom taktu priority encoder bira npr. najniži valid slot, izvodi wr_addr, ax_out, ay_out i wr_en.
- Na ivici kada RAM prihvati taj upis slot se oslobađa. Ako se u istom taktu pojavi novi rezultat baš za taj slot, novi capture ima prioritet nad clear, uz stvarni upis stare vrednosti.
- Slot nikada ne sme da izgubi prethodni rezultat. Assertion u testbench-u: dolazak novog rezultata u pun slot je greška osim ako je stari upisan na istoj ivici.
- Za pune runde P<=N, period dolaska novog rezultata po lane-u je N taktova i ima najviše P istovremenih rezultata; jedna runda se zato može isprazniti pre sledeće. Za N<P samo je jedna parcijalna runda. Nije potreban back-pressure (povratna kontrola za zaustavljanje izvora) u zadatom protokolu.
- Sistolički rezultati su raspoređeni po taktovima. Zadržaćemo isti output_manager radi modularnosti, iako je direktno prosleđivanje potencijalna optimizacija.
- U odnosu na generički FIFO, slot po lane-u olakšava istovremeno P upisa i jedan izlaz. Centralni FIFO ima složenije višestruko upisivanje.
- Ne zahtevati da rezultati izlaze u numeričkom redosledu ukoliko adresa prati svaki. Zahtev je tačan AX/AY na svakoj adresi, tačno jedan upis po telu.

## 13. Predloženi modul-po-modul interfejsi

Ovo su interni ugovori (PREDLOG), osim postojećih entity interfejsa koji su propisani. Koristiti numeric_std. Na spoljnim granicama zadržati std_logic_vector prema zadatku, unutar aritmetike koristiti signed/unsigned. Svi moduli sa stanjem: clk i sinhroni reset aktivan na '1'. A = G_ADDR_BW, P = G_P.

### 13.1 nbody_accel — zadati interfejs faze 1

~~~text
generic: G_ADDR_BW : natural := 10

in : clk, reset, start       : std_logic
     n_bodies                : std_logic_vector(A downto 0)
     eps2                    : std_logic_vector(C_R2_BW-1 downto 0)
     x_in, y_in              : std_logic_vector(C_POS_BW-1 downto 0)
     m_in                    : std_logic_vector(C_M_BW-1 downto 0)

out: busy, done              : std_logic
     cycles                  : std_logic_vector(31 downto 0)
     rd_en, wr_en            : std_logic
     rd_addr, wr_addr        : std_logic_vector(A-1 downto 0)
     ax_out, ay_out          : std_logic_vector(C_A_BW-1 downto 0)
~~~

Ne menjati ovaj interface dok ne prođe faza 1 i osnovni PYNQ. Faza 2 paralelizacija dodaje G_P i G_SYSTOLIC; hardverska integracija proširuje portove i omotač prema §6.2.

### 13.2 nbody_controller

Generici G_ADDR_BW, G_P, G_MEM_LATENCY=2.

- Ulazi: start, n_bodies (A+1), write_commit, clk, reset.
- Izlazi: rd_addr(A), rd_en, request_valid, load_target, round_base(A), round_first, round_last, busy, done, cycles(32).
- Kontrola: INIT/LOAD/STREAM/DRAIN/DONE i brojači emitovanih adresa/upisa.

### 13.3 nbody_read_delay

- Ulazi: rd_addr/request_valid, load_target, round_base, round_first/last; clk/reset.
- Izlazi: body_index, body_valid, poravnati load_target, round_base, round_first/last.
- Dva takta za metapodatke kao što ih RAM koristi za čitanje, prilagoditi tačnom interfejsu simulacionog RAM i wrapper-a.
- X/Y/M iz memorije se ne odlažu još dva dodatna takta bez potrebe — stvarni podaci stižu iz RAM-a u trenutku poravnatog taga.

### 13.4 nbody_distributor

Generici G_P, G_ADDR_BW, G_SYSTOLIC.

- Ulazi: body_x/y (18), body_m(24), body_index(A), round_base(A), body_valid, load_target, round_first/last.
- Izlazi: iste grupe odvojenih signala, po jedan isečak za svaki lane (širine P×širina jednog signala, P-bitni flag vektori).
- Broadcast zajednički registar ili sistolički lanac registara, izbor na elaboraciji. Bez stall-a.

### 13.5 nbody_input_manager

Generici G_ADDR_BW, G_LANE_ID, G_P.

- Ulazi: n_bodies, body_x/y/m, body_index, body_valid, load_target, round_base, round_first/last.
- Izlazi: xi, yi, xj, yj(18 signed), mj(24 unsigned), pair_valid, pair_first, pair_last, target_index(A).
- Lokalne ACTIVE/NEXT banke, ping-pong selekcija, usklađenost sa lokalnim paketom.
- Pair_valid=body_valid i ne-load_target i valid ACTIVE i i<N (i je indeks cilja). FIRST/LAST važe samo za valid par.
- Odgovornost modula je i inicijalno punjenje i nadzor granica. Bez SQRT/DIV/arithmetic pipeline detalja.

### 13.6 nbody_lane

- Ulazi: xi, yi, xj, yj signed(18); mj unsigned(24); eps2 unsigned(30), pair_valid, pair_first, pair_last, target_index(A).
- Izlazi: ax/ay signed(32), result_index(A), result_valid.
- Unutra instancirati distance_pipeline, reciprocal_pipeline, contribution_pipeline, nbody_accumulator, nbody_formatter i potrebne delay_line.
- Bez memorijskog adresnog generatora, bez ready signala, bez kontrole lokalnih banaka.

### 13.7 distance_pipeline (S1–S3)

- Ulazi: xi, yi, xj, yj, eps2, valid_in.
- Izlazi: dx_out/dy_out signed(19), r2_out unsigned(30), valid_out.
- Izlazi poravnati na procenjeni t4. Masa i metapodaci odvojeni.

### 13.8 sqrt

Generici G_IN_BW, G_OUT_BW, G_OUT_FRAC (natural); clk/reset, d_in/d_out i valid_in/valid_out. Dve zahtevane arhitekture, ista entity. U akceleratoru C_SQRT_IN_BW, C_SQRT_OUT_BW, C_SQRT_OUT_FRAC iz paketa.

### 13.9 div

Generici G_DIVIDEND_BW, G_DIVISOR_BW, G_QUOT_BW; clk/reset; dividend/divisor/quotient i valid_in/out. Dve zahtevane arhitekture, ista entity. U akceleratoru širine iz paketa i konstantni deljenik 2^40.

### 13.10 reciprocal_pipeline (S4–S6)

- Ulazi: r2_in unsigned(30), valid_in.
- Izlazi: inv_out unsigned(32), valid_out.
- SQRT, 23-taktni R2 bypass, R2×R i shift, DIV, saturacioni flag poravnat sa izlazom.
- Predviđena latencija 23+2+32=57.

### 13.11 contribution_pipeline (S7–S8)

- Ulazi: inv_in unsigned(32), m_in unsigned(24), dx_in/dy_in signed(19), valid_in.
- Izlazi: cx_out/cy_out signed(48), valid_out.
- Kcoef se izračuna jednom i prosledi u dva množenja; DX/DY poravnati kroz 2 interna takta.
- Latencija oko 4 takta, ne fiksirati pre verifikacije.

### 13.12 nbody_accumulator (S9)

- Ulazi: cx_in/cy_in signed(48), valid_in, first_in, last_in, target_index(A).
- Izlazi: sum_x/sum_y signed(48), sum_index(A), sum_valid.
- Dva akumulatora i logika LAST koja prosleđuje novi zbir. Nije neophodan dodatni stepen ako se rezultat iz akumulacionog registra uz LAST valid pravilno prihvati u formatter na sledećoj ivici.

### 13.13 nbody_formatter (S10)

- Ulazi: sum_x/sum_y signed(48), sum_index, sum_valid.
- Izlazi: ax/ay signed(32), result_index, result_valid.
- Zaokruživanje, saturacija i registracija poravnatih izlaza.

### 13.14 nbody_output_manager

Generici G_P, G_ADDR_BW.

- Ulazi: lane_ax(P×32), lane_ay(P×32), lane_index(P×A), lane_valid(P).
- Izlazi: ax_out, ay_out, wr_addr, wr_en, write_commit.
- Slotovi, prioritetni izbor, clear/capture; samo rezultat stabilan za prihvaćeni upis proizvodi commit.

### 13.15 delay_line

G_WIDTH : positive; G_DELAY : natural; d_in/d_out : std_logic_vector(G_WIDTH-1 downto 0), clk/reset. Vidi §7.2.

## 14. Integracija u hardveru — posebna nadogradnja

**USVOJENO:** integrator i kompletna simulaciona kontrola su odvojeni od nbody_accel aritmetičkog sistema. Prvo implementirati odvojene Kick i Drift prolaze, da bude jasna matematika, lakše testiranje i odbrana. Zadržati spojeni prolaz (kick+drift) kao alternativu za poređenje. Zadatak opisuje tri prolaza kroz memoriju po koraku, sa zajedno prvim Kick i Drift; odvojeni prolazi su funkcionalno isti uz globalnu barijeru, ali zahtevaju dodatni saobraćaj. Za konačan učinak meriti oba ako potrebno.

~~~text
# Posle inicijalnog accel(X,Y,M):
for step in range(Kstep):
    # Kick 1 (nad svim telima)
    VX = sat32(VX + ((AX + 32) >> 6))
    VY = sat32(VY + ((AY + 32) >> 6))
    # Drift (nad svim telima)
    X = sat18(X + ((VX + 65536) >> 17))
    Y = sat18(Y + ((VY + 65536) >> 17))
    if X == POS_MIN or X == POS_MAX or Y == POS_MIN or Y == POS_MAX:
        M = 0
    # Sva X/Y/M moraju biti ažurirana pre novog ubrzanja.
    AX, AY = accel(X,Y,M)
    # Tek posle svih novih ubrzanja:
    VX = sat32(VX + ((AX + 32) >> 6))
    VY = sat32(VY + ((AY + 32) >> 6))
~~~

Sve operacije u signed proširenom tipu, aritmetički pomeraj, saturacija nakon sabiranja. V iz Drift-a je novo V posle prvog Kick-a. Masa se briše i kad X/Y baš dostigne granicu bez formalnog overflow-a, ne samo kad je zbir veći ili manji od opsega. Zadržati X/Y na saturisanoj granici. Ne preskakati target sa M=0 na način koji menja izlaz Python modela.

Na kraju Kstep koraka u AX/AY memoriji treba da ostane ubrzanje za poslednje položaje. Broj accel prolaza je Kstep+1 u režimu integracije. Kstep je iz registra, od 1 do 65535. Nema dodatnog accel posle poslednjeg Kick-a.

### 14.1 Blokovski bafer integratora

Usvojena modularna radna opcija: G_BLOCK_SIZE, početno 16, nezavisno od P. Obrada min(G_BLOCK_SIZE, preostali broj tela) bez čitanja van N.

~~~text
        RAM port B
            |
      [read addresses]
            |
      [align 2-cycle reads]
            |
      [block buffer]
      [compute Kick/Drift]
            |
      [flush writes]
            |
        RAM port B
~~~

Logička reč za čuvanje rezultata jednog tela: X/Y 2×18, VX/VY 2×32, indeks 10, flag mass_zero 1 = 111 bita; 16 tela ~1776 bitova plus valid i kontrole. Za kick su dovoljni V/A ulazi, za drift X/V; ne moraju se sve sirove vrednosti čuvati u baferu ako se račun vrši u read pipeline-u. Buferska širina zavisi od stvarne interfejs arhitekture.

Predlog FSM integratora: IDLE → READ_BLOCK → DRAIN_READ → COMPUTE/STORE → FLUSH → NEXT_BLOCK → DONE. Proračun može biti u toku čitanja, ne dodavati nepotrebne čekajuće taktove; odvojeni prolazi omogućavaju da se ista aritmetika ponovo koristi.

**PROVERITI — važan otvoren problem:** §6.2 navodi da prvi i treći prolaz traju po N taktova. Sa portom B koji je jedini dozvoljen za hardver i istom RAM bankom koja se čita i upisuje, jedno čitanje i jedan upis različitih vrednosti po telu ne mogu se izdati na jedinom portu u istom taktu. Blokovski read/flush dizajn zato ima donju granicu oko 2N taktova po prolazu koji čita i upisuje istu banku, plus memorijska kašnjenja i overhead. Ne tvrditi u izveštaju da ostvaruje N taktova. Razjasniti sa nastavnikom da li je N aproksimacija ili strogi zahtev, da li se za integraciju dozvoljava drugačiji raspored portova. Ako je strogo, razmotriti odgovarajuću strukturu dvostrukih memorijskih banaka ili upotrebu drugog porta samo uz dozvolu i očuvanje procesorskog interfejsa. Ne grubo menjati AXI wrapper ili proglasiti port A slobodnim.
 
### 14.2 Alternativni spojeni prolazi

- Kick1 + Drift istog koraka mogu se spojiti u jedan prolaz i računati Xnew koristeći upravo Vnew, uz identično pojedinačno zaokruživanje i saturaciju.
- Kick2 i Kick1 narednog koraka (isto ubrzanje za iste položaje) mogu se spojiti u fizički prolaz nakon završenog accel; izvršiti dva odvojena polukoraka i saturacije, ne zameniti ih jednim neekvivalentnim sabiranjem A·dt.
- Potencijalna ušteda memorijskih transfera; veća kontrolna složenost. Sačuvati za performance poređenje, prvo funkcionalna odvojena verzija.
- U slučaju strogog zahteva brzine iz zadatka, spojeni prvi prolaz može postati glavna verzija. Ne menjati matematiku radi vremena.

### 14.3 nbody_integrator — interni interfejs

Generici G_BLOCK_SIZE, G_ADDR_BW.

- Ulazi: clk/reset, start, pass_mode (KICK ili DRIFT; eventualno COMBINED), n_bodies, x_in/y_in(18), vx_in/vy_in(32), ax_in/ay_in(32).
- Izlazi: busy, done, rd_addr, rd_en; wr_addr; x_out/y_out(18), vx_out/vy_out(32); wr_pos_en, wr_vel_en, wr_mass_zero_en.
- Vodi poravnanje read valid internim tagovima i broji prihvaćene upise. Na granici X/Y aktivira wr_mass_zero_en (menadžer memorije upisuje nulu u M na istoj adresi).
- Potrebne dozvole pristupa memoriji za konkretni pass_mode i aktivni owner. Provera da nema istovremenog čitanja i upisa različitih adresa iste fizičke banke.

## 15. Glavni kontroler simulacije i memory manager

### 15.1 nbody_sim_controller — usvojena opcija B

Posebna hijerarhijska FSM iznad akceleratora i integratora, umesto da integrator preuzme upravljanje celim sistemom.

~~~text
                    START
                      |
                    INIT
                      |
               ACCEL_INITIAL
                 /         \
           mode=0           mode=1
              |                |
             DONE            KICK1
                               |
                             DRIFT
                               |
                            ACCEL_NEW
                               |
                             KICK2
                               |
                        step_count++
                          /       \
                     more          finished
                       |               |
                     KICK1            DONE
~~~

- Prilikom starta latch-ovati mode, Kstep, N, eps2; spoljašnji status busy/done/cycles vodi master.
- nbody_accel i nbody_integrator imaju sopstvene start/busy/done signale.
- Start podređenog modula je impuls ili rising edge prema ugovoru; paziti na sticky done prethodnog poziva. Master ne sme odmah da prihvati stari done kao završetak novog poziva. Može čekati potvrdu busy/clear done i onda completion. Definisati handshake u testbench.
- Mode=0: samo jedan accel poziv, kompatibilan sa osnovnim sistemom i proverama §5.
- Mode=1: ACCEL_INITIAL + Kstep kompletnih vremenskih iteracija.
- Mem_owner: NONE, ACCEL, INTEGRATOR. Vlasništvo menjati tek kada je prethodni blok završio sve stvarne upise i izdavanje zahteva.
- DONE posle stvarno poslednjeg upisa. Cycles za mode=0 isti smisao kao u fazi 1; za mode=1 predlog broj taktova celog poziva, uz potvrdu notebook-a i dokumentovanje. Pažnja: Kstep=65535 i N=1024 sa P=1 mogu premašiti 2^32-1 taktova; ne tvrditi da 32-bitni cycles uvek predstavlja tačno trajanje celog poziva. Proveriti očekivano ponašanje (npr. saturacija ili interno širi brojač uz jasno dokumentovano mapiranje) pre promene propisane širine izlaza.

Zašto B: odgovornosti su čiste. Akcelerator zna samo kako računa ubrzanja, integrator kako radi pass, glavni sequencer zna matematički redosled. Lakše je nezavisno verifikovati blokove, zadržati fazu 1 i menjati kombinaciju prolaza. Opcija A (integrator kao glavni upravljač) ostaje za razmatranje ako deluje jednostavnije, ali duplira uloge i vezuje integraciju za kontrolu celog posla.

### 15.2 nbody_memory_manager

Poseban modul multipleksira samo port B svih relevantnih RAM-ova. Rute su adrese, dozvole, write data i read data. CPU port A ostaje isti.

| Memorija | ACCEL režim | INTEGRATOR režim |
|---|---|---|
| X/Y | read j, 18 bita iz 32 | read X/Y; write X/Y sign-extended |
| M | read j, unsigned24 | write 0 pri odlasku tela |
| AX/AY | write iz output managera | read A za Kick |
| VX/VY | ne koristi | read/write 32-bitne brzine |

Nijedan vlasnik ne sme generisati stvarni upis kad nije aktivan. Izlazi neaktivnih jedinica su bez uticaja na RAM. Read data mogu fizički stići na oba bloka, ali samo aktivni owner ih tretira kao valid. Pri prelazu vlasništva mora se isprazniti read pipeline; izbegavati pogrešnu interpretaciju zakašnjelih podataka.

### 15.3 Spoljašnji PYNQ interfejs

Zadržati imena blokova iz originalnog notebook-a i skripte:
- axi_gpio_ctrl, axi_gpio_param, axi_gpio_cycles;
- axi_bram_ctrl_x, axi_bram_ctrl_y, axi_bram_ctrl_m, axi_bram_ctrl_ax, axi_bram_ctrl_ay;
- dodatni axi_bram_ctrl_vx, axi_bram_ctrl_vy;
- nbody_bd_wrapper.vhd proširiti novim portovima i 2-taktnim čitanjem novih memorija, uz upis u istom taktu.
- ctrl bit0 = start; u nadogradnji bit1 = mode, 0 ubrzanja, 1 integracija; ctrl bits31..16 = Kstep.
- Parametri N, EPS2 i status done/busy ostaju na propisanim kanalima. Status bit0=done, bit1=busy. cycles 32-bitna vrednost.
- Koristiti tačnu postojeću vezu kanala iz §5.3, notebook-a i nbody.tcl. Ne preimenovati blokove radi kozmetike.

## 16. Performanse, izbor P i broj lanaca

Teorijski broj stream taktova ubrzanja:

    C_stream = ceil(N/P) * N

Ukupni broj:

    C_total = početak + učitavanje min(P,N) + čitanje/distribucija
              + C_stream + dreniranje aritmetike + završni upisi

Paziti da se delovi koji se preklapaju ne sabiraju kao da su sekvencijalni. Sistolička arhitektura dodaje do približno P-1 u dolasku poslednjeg lane-a. Broadcast paralelne rezultate upisuje tokom više taktova; deo upisa se poklapa sa sledećom rundom, a završni slotovi moraju da se isprazne. Tačan izraz izvesti iz simulacije FSM-a i potvrditi cycles.

| N | P=1 | P=2 | P=4 | P=8 | P=16 |
|---:|---:|---:|---:|---:|---:|
| 64 | 4096 | 2048 | 1024 | 512 | 256 |
| 512 | 262144 | 131072 | 65536 | 32768 | 16384 |
| 1024 | 1048576 | 524288 | 262144 | 131072 | 65536 |

Samo idealni stream ciklusi, bez overhead-a. P=1 na 100 MHz: N=512 ~2,621 ms, N=1024 ~10,486 ms. Ovo nisu fizička merenja niti kompletan elapsed time.

### 16.1 Latencija nije throughput

- Latencija je broj taktova od ulaza do izlaza pojedinačnog valid para.
- Throughput (propusnost) je koliko novih parova obrađujemo u jedinici vremena. Pajp dužine 67 sa II=1 posle popunjavanja prihvata novi par svakog takta.
- P lanaca idealno prihvata P parova/takt, ne P novih kompletnih ubrzanja/takt.
- P=16 i aritmetički pajp od 64 stepena su nezavisni pojmovi. Nema pravila N=64 → 64 SQRT/DIV stepena; N je broj tela, P broj nezavisnih procesnih lanaca, Q ili broj iteracija zavisi od formata aritmetike.

### 16.2 Merenje i izbor maksimalnog P

Ciljna ploča koristi FPGA xc7z020clg400-1 prema zadatku. Početni constraint 100 MHz, konkretan period T=10 ns. Testirati:

| P | Broadcast | Sistolički | Obavezno? |
|---:|---|---|---|
| 1 | da | da | da |
| 2 | da | da | da |
| 4 | da | da | da |
| 8 | da | da | da |
| 16 | pokušati | pokušati | cilj / najviše što staje |
| dodatne vrednosti | po potrebi | po potrebi | utvrđivanje najvećeg mogućeg P |

Za svaku konfiguraciju beležiti cycles, LUT (Look-Up Table — tablica koja realizuje kombinacionu logiku), FF, DSP, BRAM, WNS (Worst Negative Slack — najgora vremenska margina), Fmax, i ostvareni throughput/time. Za OOC (Out-of-Context — sinteza/implementacija pojedinačnog bloka bez ostatka sistema) i kompletan design odvojeno. Približna procena maksimalne frekvencije iz tajming izveštaja uz period T i WNS u ns: Fmax ≈ 1000/(T-WNS) MHz, uz proveru stvarnog constraint-a, clock domena i ponovljene implementacije. Ne poistovećivati synthesis estimate sa pouzdanim post-route rezultatom.

Ključno merilo nije samo najveći Fmax ili najveći P, već vreme kompletnog računa i približno P·Fmax za velike N. Sistolički prenos može poboljšati Fmax kod velikog P, ali kod malog P broadcast može biti sasvim dovoljan. P=16 nije usvojen kao garantovana fizička konfiguracija; može biti ograničen najviše širokim množenjima, SQRT/DIV logikom, rutiranjem i resursima. Izmeriti najveći P koji zaista staje i radi.

Tabela rezultata za izveštaj (popuniti tek merenjem):

| P | Raspodela | N | cycles | LUT | FF | DSP | BRAM | WNS ns | Fmax MHz | ukupno vreme |
|---:|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | broadcast | 512 | | | | | | | | |
| 1 | systolic | 512 | | | | | | | | |
| 2 | broadcast | 512 | | | | | | | | |
| 2 | systolic | 512 | | | | | | | | |
| 4 | broadcast | 512 | | | | | | | | |
| 4 | systolic | 512 | | | | | | | | |
| 8 | broadcast | 512 | | | | | | | | |
| 8 | systolic | 512 | | | | | | | | |
| 16 | broadcast | 512 | | | | | | | | |
| 16 | systolic | 512 | | | | | | | | |

Integracija u hardveru je Amdahlov zakon u praksi: kada je N² kernel ubrzan, Python/NumPy, učitavanje položaja i čitanje ubrzanja postaju relativno veliki deo ukupnog vremena. Prava korist meri se iz Python-a end-to-end za N=64 i 512, za osnovnu verziju, paralelnu verziju i integrisanu verziju. Po potrebi meriti posebno transfer, NumPy i vreme accelerator cycles.

## 17. Plan verifikacije

**Pravilo:** prvo bit-egzaktno, zatim optimizacija i timing. Bit-egzaktno znači da svaki rezultat u fiksnom zarezu ima identičan binarni zapis kao referentni Python, ne samo približno jednako fizičko ubrzanje.

### 17.1 SQRT

- Koristiti sqrt_tb.vhd i hdl/sim_fajlovi/sqrt_input.txt, sqrt_output.txt. Zameniti dostavljeni dummy proces stvarnim DUT (Device Under Test — modul koji se testira) i testirati obe architecture.
- Za konfiguraciju 16/16/8 test svih 65536 ulaza; proveriti i sekvencijalnu i pajpovanu verziju. Dodatno najmanje dve konfiguracije generika, uključujući 30/23/8 za akcelerator i neparnu širinu ulaza.
- Nule, maksimum, savršeni kvadrati i vrednosti oko njih; nekoliko hiljada nasumičnih uzoraka za šire konfiguracije.
- valid uz svaki takt, valid sa rupama, reset usred pipeline-a, ne duplirati niti izgubiti izlaz.
- Porediti latenciju, resurse i Fmax sekvencijalne i pajpovane arhitekture (tražene konfiguracije iz §2).
- Prethodni razgovor sadrži ideju i ranije skice sqrt koda; ovde se ne pretpostavlja da postoje lokalni završni VHDL fajlovi ili da je stvarni RTL već prošao simulator.

### 17.2 DIV

- Koristiti div_tb.vhd i div_dividend.txt/div_divisor.txt/div_quotient.txt. Zameniti dummy proces instancom stvarnog DIV.
- Konfiguracija 41/32/32 i još najmanje dve kombinacije generika prema §3.
- Divisor=0, dividend=0, divisor=1 unutar važećeg opsega, kvocijent maksimalan, slučajevi ostatka nula/nenula; proveriti pretpostavku o predstavljivom količniku.
- Za reciprocal poseban test R3=0,1,255,256,257 i maksimalna vrednost.
- Propisani pomerani delilac i alternativni pokretni ostatak porediti samo na validnom opsegu, plus dokumentovani posebni slučajevi. Različite algoritme ne podmetati kao istu mikroarhitekturu.
- Latencija, kontinuirani valid, rupe, reset, resursi LUT/FF/DSP i Fmax.

### 17.3 Jedan aritmetički lanac

- Direktno uvesti nekoliko poznatih parova, porediti međurezultate DX/DY/R2/R/R3/INV/Kcoef/CX/CY sa modelom.
- Posebno negativne razlike, krajnji signed brojevi, saturacija, rounding na tačnoj polovini, nulte mase i i=j.
- Kontinuirani ulazi različitog tipa i mase, nasumični valid gap-ovi; proveriti da svaki operand stiže sa svojim metadata.
- N=1 FIRST=LAST, dve uzastopne runde bez pauze, LAST neposredno pre sledećeg FIRST. Doprinos na LAST nije izostavljen.
- Takt izlaza proveriti scoreboard-om (lista očekivanih rezultata/tagova i njihovih očekivanih ciklusa), a ne samo očitavanjem jedinog rezultata iz waveform-a (talasnog oblika).

### 17.4 Akcelerator i paralelna nadogradnja

Originalni nbody_tb.vhd i python/nbody_model.ipynb koriste se kao osnova. U simulaciji obavezni N=1,2,37,64; dodatno 512 i granični 1024 koliko resursi simulatora dopuštaju. Na ploči N=1,2,37,64,255,512; proveriti i trajanje za N=1024.

- P = 1,2,4,8 i dodatni P koji staju. Oba režima distribucije.
- N<P, N=P, N=P+1, N nedeljivo sa P, N=1024. Ako generik dozvoljava i P koji nije stepen dvojke, npr. P=3. Ako ograničen, jasno dokumentovati.
- Prefetch NEXT kada j==N-1, provera promene banke bez pauze, stale valid posle poslednje runde.
- Za svaki i brojač stvarnih upisa mora biti 1, nema vanopsežnih adresa, tačni AX i AY za svaki i, tačno N upisa.
- Stres izlaznih slotova npr. N=P, back-to-back runde, istovremeni capture/clear.
- U slučaju sistoličke raspodele provera lokalnih first/last pomerenih p taktova.
- Start pulse, start koji je zadržan više taktova, repeated start posle završenog poziva, sticky done, reset usred posla, busy i cycles. Proveriti RAM latenciju i poslednji rd_en.
- U simulaciji i na ploči compare celokupne arrays, ne tek jedan par/izabrani rezultat.

### 17.5 Integrator i hardverska simulacija

- Uporediti sve X/Y, VX/VY, AX/AY, M sa integrate_hw za Kstep=1 i 8, N=37,64,512, u simulaciji i na ploči.
- Testirati posebno X/Y na POS_MIN/POS_MAX i prekoračenju obe granice, negativne V/A, zasićenje V, rounding, mass_zero pre novog accel.
- K=1 mora imati inicijalni i još jedan račun A. Ne koristiti A iz pogrešnog vremena u Kick2.
- Provera da posle svakog bloka nema čitanja van N; N koji nije deljiv G_BLOCK_SIZE. N=1 i blok veći od N.
- Proveriti vlasništvo porta B i odsustvo write hazard-a, uključujući prelaze između prolaza.
- Režim 0 i dalje prolazi sve originalne testove.
- N=64 i 512 end-to-end vreme iz Python-a za sve tri verzije.
- Dve galaksije: jedan poziv po kadru, kadrovi bit-identični simulate_hw, sačuvati frames_fpga.npz prema notebook-u i proveriti na računaru (§7 notebook-a; osnovni prikaz §6).

## 18. Organizacija fajlova i redosled implementacije za Codex

Ne počinjati pisanje 16 lane-ova i integratora dok osnovni lane nije proveren. Predloženi moduli za hdl/ (entity nazive iz zadatka striktno zadržati):

~~~text
hdl/
  nbody_pkg.vhd              # zadate konstante; ne dirati bez razloga
  sqrt.vhd                   # jedna entity, dve architecture
  div.vhd                    # jedna entity, dve architecture
  delay_line.vhd
  distance_pipeline.vhd
  reciprocal_pipeline.vhd
  contribution_pipeline.vhd
  nbody_accumulator.vhd
  nbody_formatter.vhd
  nbody_lane.vhd
  nbody_controller.vhd
  nbody_read_delay.vhd
  nbody_distributor.vhd
  nbody_input_manager.vhd
  nbody_output_manager.vhd
  nbody_accel.vhd            # postojeći top, propisan interfejs faze 1
  nbody_integrator.vhd       # faza 2
  nbody_sim_controller.vhd   # faza 2
  nbody_memory_manager.vhd   # faza 2
  nbody_bd_wrapper.vhd       # postojeći, proširiti tek faza 2
  body_ram.vhd
  RAM_definitions_PK.vhd
  sqrt_tb.vhd
  div_tb.vhd
  nbody_tb.vhd
  [dodatni testbench-ovi]
  sim_fajlovi/
python/
  nbody_model.py
  nbody_model.ipynb
  nbody_pynq.ipynb
nbody.tcl
Zadatak.pdf
Mali izvestaj - faza 1.docx
~~~

Po potrebi dve arhitekture mogu biti u odvojenim VHDL fajlovima uz jednu definiciju entity. nbody.tcl pronalazi entity, očekuje da se ne definiše duplo. Dodati nove source fajlove u skriptu/compile order gde je potrebno (paket pre korisnika, child entity pre direct instantiation). VHDL-93 kompatibilnost: ne koristiti process(all) i VHDL-2008 port čitanje bez eksplicitne dozvole. Kod čitljiv, signali definisanih širina, bez nestandardnih biblioteka ili neobjašnjenih magic brojeva koje format određuje.

### 18.1 Milestones

1. Pregledati arhivu i tačne generike/portove iz §2/§3 i testbench-a. Sačuvati originalne fajlove u verzionoj kontroli.
2. SQRT seq i pipe: simulator, golden vectors, latencija, sinteza/implementacija, uporediti resurse.
3. DIV seq i pipe: isti postupak; odabrati usklađen algoritam za ocenjivanje.
4. delay_line i distance/reciprocal/contribution pipeline: lokalni testovi i potvrda kumulativnih latencija.
5. Akumulator i formatter, lane sa metapodacima.
6. nbody_accel P=1: RAM protokol, ACTIVE/NEXT, controller, output manager, postojeći testbench. Sva poređenja bit-egzaktna.
7. Popuniti mali izveštaj faze 1 (blok šeme, algoritmi, generici, latencije, resursi, rezultati testova).
8. Osnovna faza 2: Vivado block design, PYNQ, nbody.bit i nbody.hwh, Python program/notebook, verifikacija i animacija. Ne gubiti kompatibilnost.
9. Parametrizacija P, broadcast sa P=2/4/8, testovi, zatim systolic, merenje oba. P=16 ili maksimalno što staje.
10. Integrator kao nezavisan blok, testovi rounding/saturation.
11. Sim controller i memory manager, proširenje wrapper-a i PYNQ kontrolnih registara, mode=0 regresija.
12. Kstep=1/8, sve bit-egzaktne provere, merenje vremena, galaksije, izveštaj i odbrana.

### 18.2 Izveštaj i artefakti

- Skica arhitekture sistema i aritmetičkog lanca; sheme seq/pipe sqrt i div; FSM i tok memorijskih podataka.
- Tabele resursa i Fmax iz stvarnog Vivado izveštaja, latencije i broj taktova iz testova.
- Razdvojiti idealni throughput od izmerenog vremena.
- VHDL izvori, testbench-ovi, TCL (Tool Command Language — jezik skripti Vivado), Python/notebook, bitstream i handoff fajl. PYNQ očekuje nbody.bit/nbody.hwh sa usklađenim imenom.
- Navesti verziju, target FPGA, period takta, P, distribuciju, N, konfiguraciju generika i test rezultate.
- Uskladiti izlaznu dokumentaciju sa Mali izvestaj - faza 1.docx i uputstvom u Zadatak.pdf, ne zasnivati je samo na ovom dokumentu.

## 19. Sačuvane ideje za proširenje i poređenje

Ne moraju sve biti implementirane. Poenta je da postoje jasan baseline i merljiv razlog za promenu.

| Ideja | Potencijalna korist | Cena / rizik | Prioritet |
|---|---|---|---|
| SQRT uniform vs rastuće širine | Manje FF/LUT u optimizovanoj verziji | Generički RTL složeniji; synth može već eliminisati nule | Test ako ima vremena |
| DIV pomerani delilac vs pokretni ostatak | Uža aritmetika parcijalnog ostatka | Zadatak propisuje prvi algoritam | Prvo potvrda |
| Ping-pong vs copy ACTIVE/NEXT | Bez kopiranja, prirodan swap | Mux i kontrola selekta | Usvojeno ping-pong |
| Posebno učitavanje tela i vs prefetch | Prefetch uklanja ~N dodatnih memorijskih čitanja u toku posla | Dve banke i valid | Usvojeno prefetch, teorijski porediti |
| Broadcast vs systolic | Systolic potencijalno bolje rutiranje i Fmax | Dodatni reg i skew, kašnjenje | Obavezno poređenje |
| Reset svih registara vs valid-only | Valid-only može dati manje resursa, SRL | Manje pregledno u simulaciji | Kasnije |
| Interleaved akumulatori | Popravka kritične feedback putanje | Više registara i završno sabiranje | Samo ako tajming ne prolazi |
| Lokalni vs centralni formatter | Centralni može deliti logiku saturacije | Širi bafer, drugačije kašnjenje | Poređenje po potrebi |
| Slotovi vs FIFO | Slotovi podržavaju paralelne dolaske bez višestrukog write FIFO-a | Prioritetni encoder | Slotovi usvojeni |
| Odvojeni vs spojeni Kick/Drift | Spojeni manji saobraćaj | Kontrolna i aritmetička ekvivalentnost | Važno za performance |
| Block buffer vs interleaved/dodatne banke integratora | Veća propusnost memorije | Dodatni portovi ili memorija menjaju sistem | Proveriti sa nastavnikom |
| Poseban sim controller vs master u integratoru | Čistije odgovornosti, kompatibilnost | Više interfejsa | Poseban usvojen |
| P=16 ili više | Potencijalno manje vreme | DSP/LUT/BRAM/route limit | Tek posle P<=8 |
| Aproksimacija recipročnog korena, LUT/Newton | Može eliminisati dugačak SQRT+DIV pajp | Nije isto što i obavezni bit-egzaktni algoritam | Samo teorijsko proširenje, ne u graded kernel |

## 20. Odbrana — kako obrazložiti odluke

**Zašto modul po modul?** Svaki blok ima tačno jednu funkciju i definisan interfejs. Lakše se izoluje greška, upoređuje referentni model, meri resurs i menja jedna arhitektura. Nisu svi moduli fizički nezavisni čipovi; sintetizator ih mapira na FPGA.

**Zašto Python i CPU ostaju ako imamo akcelerator?** ARM obrađuje konfiguraciju, učitava memorije, pokreće računski posao i prikazuje kadar. Prvo CPU vodi numerički vremenski korak, zatim taj deo premeštamo u PL zbog overheada, ali ne izbacujemo procesor iz sistema.

**Zašto ne rising + falling edge za polukorake?** Polukorak je deo simuliranog vremena (množenje sa dt/2), ne period hardverskog takta. Sve se radi sinhrono na rastućoj ivici, a faktor je bit shift.

**Zašto ne 64 stepena za 64 tela?** To su različite veličine. SQRT daje 23 bita rezultata i ima 23 digit-by-digit iteracije. DIV daje 32 bita količnika i ima 32 iteracije. N određuje koliko parova šaljemo kroz njih, P koliko kopija imamo. Latencija nije isto što i propusnost.

**Zašto uopšte sekvencijalni sqrt/div?** Zadatak traži obe realizacije. Sekvencijalni štedi površinu ponavljanjem iste aritmetike, pajp umnožava stepen radi II=1. Uporediti realne resurse i vreme.

**Zašto fiksni zarez?** Zadatak garantuje određen format i bit-egzaktnost; pomeraji su jeftini, aritmetika i neophodna preciznost su determinističke. Široke međurezultate sužavamo tek na definisanim granicama.

**Zašto raste širina SQRT stepena?** Nakon k bitova rezultat i ostatak su matematički ograničeni. Ne čuvamo bitove koji su sigurno nula. Ovo je ušteda na logičkom nivou, stvarne uštede pokazuju sinteza i place & route.

**Zašto adresiranje unutar lanca?** Adresa i je tag, registri ciljnih koordinata su lokalni, a j dolazi iz zajedničke memorije. Lane ne čita sopstveni RAM. Rezultat nosi svoju adresu kroz putanju podataka, jer su runde preklopljene.

**Zašto NEXT može da se učita bez dodatnog RAM porta?** Svaka runda već pročita sva tela j. Među njima su i ciljevi sledeće runde. Registri NEXT ih hvataju na odgovarajućoj adresi.

**Zašto ping-pong umesto kopiranja?** Promena jednog selekta menja ulogu dve banke. Nema obaveznog kopiranja sadržaja pri smeni. Mux nije besplatan, pa je kopiranje upotrebljiva alternativa za poređenje.

**Zašto sistolička arhitektura nije primarna od prvog dana?** Broadcast je jednostavniji baseline i jasan za odbranu. Kod više lane-ova fan-out i rutiranje pogoršavaju timing. Sistolički prenosi iste podatke u susedne registre uz fazni pomak; uz isti algoritam merimo tradeoff.

**Zašto lokalni FIRST/LAST?** U sistoličkom prenosu lane p dobija pakete p taktova kasnije. Tako lokalni tag određuje granice runde, a banke i akumulacija ne zavise od pogrešnog globalnog trenutka.

**Zašto ne čekamo završetak cele runde?** Poslednji par prethodne runde je već u aritmetičkom pajpu. Sledeći par ima novi cilj i svoj tag. Time se održava II=1; akumulator prima operacije redom.

**Zašto slotovi na izlazu?** Memorija ima jedan upisni port za AX/AY. Paralelni rezultati ne mogu svi direktno u isti RAM takt; slotovi ih bez gubitka zadržavaju. Adresa se čuva uz podatak, pa arbitraža ne mora da sortira.

**Zašto poseban integrator i master?** Matematički algoritam diktira redosled između accel i update. Razdvajanjem sačuvamo osnovni rad, verifikujemo pass zasebno, a master kontroliše barijere i vlasništvo memorije. Integracija u PL rešava komunikacioni overhead kada je račun ubrzanja već optimizovan.

**Kako dokazujemo da je rezultat dobar?** Bit-po-bit poređenje sa nbody_model.py, test graničnih slučajeva, provera upisa i valid/tag latencija, simulacija i fizička PYNQ demonstracija. Resurse i brzinu pokazujemo merenjima, ne procenom.

## 21. Otvorene stavke pre konačnog RTL-a

- [ ] Tačan interfejs sqrt entity i latencije seq/pipe prema §2 i testbench-u.
- [ ] Usaglasiti izbor DIV algoritma sa §3.2; alternativni pokretni ostatak samo uz dozvolu za zvanični deo ili kao dodatak.
- [ ] Tačne širine internih trial/subtraction/rounding međurezultata, test maksimalnih i negativnih operanada.
- [ ] Potvrditi latencije svake instance i ukupnu procenu 67; aktualizovati delay konstante.
- [ ] Potvrditi edge-level RAM protokol, rd_en oba takta, poslednji upis i cycles off-by-one.
- [ ] Implementacija/vremenska provera ACTIVE/NEXT istovremenog upisa i swap-a.
- [ ] Potvrda da output slotovi ne overflow-uju ni za najmanje N i sva P.
- [ ] Timing, resursi i stvarni maksimalni P na ciljnom čipu; P=16 nije unapred garantovan.
- [ ] Razjasniti N-taktni zahtev integratora i dozvoljene portove/memorijske nadogradnje sa nastavnikom.
- [ ] Izmeriti odvojene i spojene prolaze integratora ako se zadrže obe verzije.
- [ ] Definisati i proveriti master cycles za mode=1, handshake i sticky done.
- [ ] Završiti propisane provere i popuniti tabele stvarnim merenjima.

---

**Zaključak:** prvo pravimo ispravan, modularan, bit-egzaktan jednopajpni accelerator sa jasnim vremenskim protokolom. Zatim dokazujemo ga na PYNQ, umnožavamo lane-ove bez umnožavanja RAM čitanja, poređujemo broadcast i sistolički transfer, i na kraju selimo numeričku integraciju u hardver. Arhitektura je dovoljno jednostavna da se brani studentski, ali ostavlja jasne, merljive mogućnosti optimizacije. Nijednu procenu resursa, frekvencije ili implementacione latencije ne predstavljati kao rezultat sinteze dok nije izmerena.
