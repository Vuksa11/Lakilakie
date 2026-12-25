"""
Pravi test vektore za testbenceve faze 2 (direktorijum tb/).

Sve ocekivane vrednosti racuna zadati model nbody_model.py, koji se ovde samo koristi i
ne menja. Pokretanje (potreban je numpy):

    python make_vectors.py                 # upisuje u ../tb/vektori
    python make_vectors.py direktorijum    # upisuje u zadati direktorijum
    python make_vectors.py --veliki dir    # samo dugi primeri (N = 512 i 1024)

Brojevi u fajlovima .txt za pojedinacne module su binarni, jer VHDL-93 ne moze da procita
cele brojeve sire od 32 bita. Poddirektorijumi int_n<N>_k<K> imaju iste nazive i
formate fajlova kao notebook nbody_model.ipynb (odeljci 4 i 7), pa sluze i za dati nbody_tb.
"""
import os
import sys

import numpy as np

import nbody_model as nm

EPS = 0.03
EPS2 = int(round(EPS * EPS * 2**nm.F_R2))       # 15099
B = nm.to_binary


def write_lines(path, lines):
    with open(path, 'w', newline='\n') as f:
        for line in lines:
            f.write(line + '\n')


# ------------------------------------------------------------------ ceo akcelerator
def accel_cases(rng):
    """za svaki primer: red 'N eps2', pa N redova x y m ax ay"""
    pos, _, m, _ = nm.two_galaxies(n_disk=511)
    gx, gy, gm, eps2 = nm.to_fixed(pos, m, EPS)
    m_max = 2**nm.M_BW - 1
    cases = []
    for n in (1, 2, 3, 4, 5, 7, 8, 9, 15, 16, 17, 31, 33, 37, 64):
        cases.append((gx[:n], gy[:n], gm[:n], eps2))
    # slucajni raspored u celom opsegu, sa ponekim telom mase nula
    for n in (6, 12, 24):
        mm = rng.integers(0, m_max + 1, n)
        mm[rng.random(n) < 0.2] = 0
        cases.append((rng.integers(nm.POS_MIN, nm.POS_MAX + 1, n),
                      rng.integers(nm.POS_MIN, nm.POS_MAX + 1, n), mm, eps2))
    # bliska teska tela i malo eps2: zasicenje INV (K je najvece moguce), a zbir doprinosa
    # reda velicine 1000 LSB po telu izlazi iz opsega izlaza, u oba smera
    n = 12
    cases.append((rng.integers(-500, 501, n), rng.integers(-500, 501, n), np.full(n, m_max), 100))
    # sva tela na istom mestu
    cases.append((np.full(4, 777), np.full(4, -888), np.full(4, m_max), eps2))
    lines, saturated = [], False
    for x, y, mi, e in cases:
        ax, ay = nm.accel_hw(x, y, mi, e)
        saturated |= bool((ax == nm.A_MAX).any() and (ax == nm.A_MIN).any())
        lines.append(f'{len(x)} {e}')
        lines += [' '.join([B(x[i], 18), B(y[i], 18), B(mi[i], 24), B(ax[i], 32), B(ay[i], 32)])
                  for i in range(len(x))]
    assert saturated, 'nijedan primer ne zasicuje izlaz u oba smera'
    return lines


# ------------------------------------------------------------------ integracija
def one_pass(mode, x, y, m, vx, vy, ax, ay):
    """Jedan prolaz integratora: bit 0 = kick, bit 1 = drift (isti koraci kao u integrate_hw)."""
    x, y, m, vx, vy = (np.array(v, dtype=np.int64) for v in (x, y, m, vx, vy))
    if mode & 1:
        vx, vy = nm.half_kick_hw(vx, ax), nm.half_kick_hw(vy, ay)
    if mode & 2:
        x, y = nm.drift_hw(x, vx), nm.drift_hw(y, vy)
        m[(x == nm.POS_MIN) | (x == nm.POS_MAX) | (y == nm.POS_MIN) | (y == nm.POS_MAX)] = 0
    return x, y, m, vx, vy


def kick_drift_vectors(rng):
    """mode pos vel acc | pos' vel' limit"""
    lines = []
    for mode in (1, 2, 3):
        cases = []
        for p in (nm.POS_MIN, nm.POS_MIN + 1, 0, nm.POS_MAX - 1, nm.POS_MAX):
            for v in (nm.V_MIN, -196608, -65537, -65536, -65535, -1, 0, 1, 65535, 65536, 196607, nm.V_MAX):
                for a in (nm.A_MIN, -33, -32, -31, 0, 31, 32, 33, nm.A_MAX):
                    cases.append((p, v, a))
        for _ in range(300):
            cases.append((int(rng.integers(nm.POS_MIN, nm.POS_MAX + 1)),
                          int(rng.integers(nm.V_MIN, nm.V_MAX + 1)), int(rng.integers(nm.A_MIN, nm.A_MAX + 1))))
        for p, v, a in cases:
            x, _, m, vx, _ = one_pass(mode, [p], [0], [1], [v], [0], np.array([a]), np.array([0]))
            limit = int(m[0] == 0)
            lines.append(' '.join([B(mode, 2), B(p, 18), B(v, 32), B(a, 32),
                                   B(x[0], 18), B(vx[0], 32), str(limit)]))
    return lines


def random_state(rng, n, speed):
    """Slucajno stanje; speed je najveca brzina u jedinicama formata Q8.24."""
    return (rng.integers(nm.POS_MIN + 1, nm.POS_MAX, n), rng.integers(nm.POS_MIN + 1, nm.POS_MAX, n),
            rng.integers(1, 2**20, n), rng.integers(-speed, speed + 1, n), rng.integers(-speed, speed + 1, n))


def integrator_cases(rng):
    """za svaki primer: red 'N mode', pa N redova x y m vx vy ax ay | x' y' m' vx' vy'"""
    lines, left = [], 0
    for n in (1, 2, 5, 15, 16, 17, 31, 32, 37, 64):
        for mode in (1, 2, 3):
            x, y, m, vx, vy = random_state(rng, n, nm.V_MAX)
            ax, ay = (rng.integers(nm.A_MIN, nm.A_MAX + 1, n) for _ in range(2))
            x2, y2, m2, vx2, vy2 = one_pass(mode, x, y, m, vx, vy, ax, ay)
            left += int((m2 == 0).sum())
            lines.append(f'{n} {mode}')
            for i in range(n):
                lines.append(' '.join([B(x[i], 18), B(y[i], 18), B(m[i], 24), B(vx[i], 32), B(vy[i], 32),
                                       B(ax[i], 32), B(ay[i], 32),
                                       B(x2[i], 18), B(y2[i], 18), B(m2[i], 24), B(vx2[i], 32), B(vy2[i], 32)]))
    assert left > 0
    return lines


# ------------------------------------------------------------------ primeri u formatu notebook-a
def write_case(directory, x, y, mi, eps2, vx, vy, k):
    """Pocetno stanje, ubrzanja za njega i stanje posle k koraka; vraca koliko tela je izaslo."""
    os.makedirs(directory, exist_ok=True)
    path = lambda name: os.path.join(directory, name)
    n = len(x)
    ax, ay = nm.accel_hw(x, y, mi, eps2)
    for name, values in (('x', x), ('y', y), ('m', mi), ('vx', vx), ('vy', vy)):
        nm.write_file(path(name + '_init.dat'), values, 32, 1024)
    nm.write_file(path('ax_expected.txt'), ax, 32)
    nm.write_file(path('ay_expected.txt'), ay, 32)
    write_lines(path('nbody_params.txt'), [str(n), str(eps2)])
    write_lines(path('int_params.txt'), [str(n), str(eps2), str(k)])
    x_k, y_k, vx_k, vy_k, ax_k, ay_k, m_k = nm.integrate_hw(x, y, mi, vx, vy, eps2, k)
    write_lines(path('int_expected.txt'),
                [f'{i} {x_k[i]} {y_k[i]} {vx_k[i]} {vy_k[i]} {m_k[i]}' for i in range(n)])
    # dodatak u odnosu na notebook: ubrzanja koja posle K koraka ostaju u memorijama ax i ay
    write_lines(path('int_acc_expected.txt'), [f'{i} {ax_k[i]} {ay_k[i]}' for i in range(n)])
    return int(((np.asarray(mi) != 0) & (m_k == 0)).sum())


def write_galaxies(out, n, k):
    """Dve galaksije, prvih n od 1024 tela, kao u notebook-u."""
    pos, vel, mass, _ = nm.two_galaxies(n_disk=511)
    x, y, mi, eps2 = nm.to_fixed(pos[:n], mass[:n], EPS)
    vx, vy = nm.to_velocity(vel[:n])
    write_case(os.path.join(out, f'int_n{n}_k{k}'), x, y, mi, eps2, vx, vy, k)


# Svaki fajl ima svoje seme slucajnih brojeva, pa ne zavisi od ostalih.
FILES = (('accel_cases', accel_cases, 4), ('kick_drift_vectors', kick_drift_vectors, 5),
         ('integrator_cases', integrator_cases, 6))


def main():
    big = '--veliki' in sys.argv
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    here = os.path.dirname(os.path.abspath(__file__))
    out = args[0] if args else os.path.join(here, '..', 'tb', 'vektori')
    os.makedirs(out, exist_ok=True)

    if big:
        for n, k in ((512, 1), (512, 8), (1024, 1)):
            write_galaxies(out, n, k)
        print('dugi primeri upisani u', os.path.normpath(out))
        return

    for name, make, seed in FILES:
        lines = make(np.random.default_rng([2627, seed]))
        write_lines(os.path.join(out, name + '.txt'), lines)
        print(f'{name + ".txt":24s} {len(lines):5d} redova')
    for n, k in ((1, 1), (2, 3), (37, 1), (37, 8), (64, 1), (64, 8)):
        write_galaxies(out, n, k)
    # brza tela blizu granice: deo tela napusta simulaciju u razlicitim koracima
    x, y, mi, vx, vy = random_state(np.random.default_rng([2627, 7]), 20, 120 << nm.F_V)
    left = write_case(os.path.join(out, 'int_izlazak'), x, y, mi, EPS2, vx, vy, 6)
    print(f'int_izlazak: {left} od 20 tela napusta simulaciju')
    assert 3 <= left <= 17
    print('upisano u', os.path.normpath(out))


if __name__ == '__main__':
    main()
