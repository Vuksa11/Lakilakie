"""
Pravi test vektore za testbenceve faze 1 (direktorijum tb/).

Sve ocekivane vrednosti racuna zadati model nbody_model.py, koji se ovde samo koristi i
ne menja. Pokretanje (potreban je numpy):

    python make_vectors.py                 # upisuje u ../tb/vektori
    python make_vectors.py direktorijum    # upisuje u zadati direktorijum

Brojevi u fajlovima .txt za pojedinacne module su binarni, jer VHDL-93 ne moze da procita
cele brojeve sire od 32 bita. Poddirektorijumi n<N> imaju iste nazive i formate
fajlova kao notebook nbody_model.ipynb (odeljak 4).
"""
import math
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


# ------------------------------------------------------------------ parovi tela (S1-S8)
def r3_of(r2):
    return (r2 * math.isqrt(r2 << (2 * nm.SQRT_OUT_FRAC))) >> nm.S_R3


def pair_vectors(rng):
    """xi yi xj yj mj eps2 | dx dy r2 inv cx cy"""
    cases = [(0, 0, 19661, 26214, 8388608, EPS2)]                   # tabela 12 iz zadatka
    m_max = 2**nm.M_BW - 1
    edge = [nm.POS_MIN, nm.POS_MIN + 1, -1, 0, 1, nm.POS_MAX - 1, nm.POS_MAX]
    # krajnje vrednosti polozaja i mase
    for _ in range(400):
        xi, yi, xj, yj = (int(rng.choice(edge)) for _ in range(4))
        cases.append((xi, yi, xj, yj, int(rng.choice([0, 1, m_max])), EPS2))
    # telo samo sa sobom
    for _ in range(20):
        x, y = (int(v) for v in rng.integers(nm.POS_MIN, nm.POS_MAX + 1, 2))
        cases.append((x, y, x, y, m_max, EPS2))
    # granica zasicenja reciprocne vrednosti: R3 = 0, 1, 2, 254 .. 258 (za dx = dy = 0 je R2 = EPS2)
    wanted = {r3: [] for r3 in (0, 1, 2, 254, 255, 256, 257, 258)}
    for r2 in range(0, 12000):
        if r3_of(r2) in wanted:
            wanted[r3_of(r2)].append(r2)
    for r3, r2s in wanted.items():
        for r2 in {r2s[0], r2s[len(r2s) // 2], r2s[-1]}:
            cases.append((5, 5, 5, 5, m_max, r2))
            # isto R2, ali sa dx != 0, pa i doprinos zavisi od INV: DX^2 = 256 doprinosi 1
            if r2 >= 1:
                cases.append((0, 0, 16, 0, m_max, r2 - 1))
                cases.append((0, 0, 0, -16, m_max, r2 - 1))
    # veoma bliska tela uz malo eps2
    for _ in range(400):
        dx, dy = (int(v) for v in rng.integers(-300, 301, 2))
        cases.append((0, 0, dx, dy, int(rng.integers(0, m_max + 1)), int(rng.integers(1, 12001))))
    # dve galaksije
    pos, _, m, _ = nm.two_galaxies(n_disk=255)
    x, y, mi, eps2 = nm.to_fixed(pos, m, EPS)
    for _ in range(800):
        i, j = (int(v) for v in rng.integers(0, len(x), 2))
        cases.append((int(x[i]), int(y[i]), int(x[j]), int(y[j]), int(mi[j]), eps2))
    # slucajne vrednosti iz celog opsega
    for _ in range(800):
        p = [int(v) for v in rng.integers(nm.POS_MIN, nm.POS_MAX + 1, 4)]
        cases.append((*p, int(rng.integers(0, m_max + 1)), int(rng.integers(0, 2**20))))

    lines, seen_r3 = [], set()
    for xi, yi, xj, yj, mj, eps2 in cases:
        _, _, v = nm.accel_hw([xi, xj], [yi, yj], [0, mj], eps2, intermediates=True)
        g = {k: int(a[0, 1]) for k, a in v.items() if k not in ('accx', 'accy')}
        seen_r3.add(g['r3'])
        assert g['r2'] < 2**nm.R2_BW and g['r3'] < 2**nm.R3_BW and g['k'] < 2**nm.K_BW
        lines.append(' '.join([B(xi, 18), B(yi, 18), B(xj, 18), B(yj, 18), B(mj, 24), B(eps2, 30),
                               B(g['dx'], 19), B(g['dy'], 19), B(g['r2'], 30), B(g['inv'], 32),
                               B(g['cx'], 48), B(g['cy'], 48)]))
    assert set(wanted) <= seen_r3
    return lines


# ------------------------------------------------------------------ formatiranje izlaza (S10)
def format_vectors(rng):
    """acc a"""
    top, low = nm.A_MAX << nm.S_A, nm.A_MIN << nm.S_A
    acc = [2**47 - 1, -2**47, 0]
    acc += [base + d for base in (0, top, low, 1 << 20, -(1 << 20)) for d in range(-40, 41)]
    acc += [int(v) for v in rng.integers(-2**47, 2**47, 400)]
    acc += [int(v) for v in rng.integers(-2**36, 2**36, 600)]
    return [f"{B(a, 48)} {B(int(np.clip((a + (1 << (nm.S_A - 1))) >> nm.S_A, nm.A_MIN, nm.A_MAX)), 32)}"
            for a in acc]


# ------------------------------------------------------------------ ceo lanac: runde parova
def lane_vectors(rng):
    """prvi red: eps2; zatim xi yi xj yj mj first last index | ax ay (vaze uz last)"""
    pos, _, m, _ = nm.two_galaxies(n_disk=255)
    x, y, mi, eps2 = nm.to_fixed(pos, m, EPS)
    lines = [B(eps2, 30)]
    for n in (1, 1, 2, 1, 3, 5, 1, 37, 2, 1, 1, 64, 1, 100, 7, 7, 7):
        pick = rng.integers(0, len(x), n)
        i = int(rng.integers(0, n))
        ax, ay = nm.accel_hw(x[pick], y[pick], mi[pick], eps2)
        index = int(rng.integers(0, 1024))
        for j in range(n):
            lines.append(' '.join([B(x[pick[i]], 18), B(y[pick[i]], 18), B(x[pick[j]], 18),
                                   B(y[pick[j]], 18), B(mi[pick[j]], 24), str(int(j == 0)),
                                   str(int(j == n - 1)), B(index, 10), B(ax[i], 32), B(ay[i], 32)]))
    return lines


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


# ------------------------------------------------------------------ primeri u formatu notebook-a
def write_case(directory, n):
    """Ulaz i ocekivani izlaz za dati nbody_tb: prvih n od 1024 tela, kao u notebook-u."""
    os.makedirs(directory, exist_ok=True)
    path = lambda name: os.path.join(directory, name)
    pos, _, mass, _ = nm.two_galaxies(n_disk=511)
    x, y, mi, eps2 = nm.to_fixed(pos[:n], mass[:n], EPS)
    ax, ay = nm.accel_hw(x, y, mi, eps2)
    nm.write_file(path('x_init.dat'), x, 32, 1024)
    nm.write_file(path('y_init.dat'), y, 32, 1024)
    nm.write_file(path('m_init.dat'), mi, 32, 1024)
    nm.write_file(path('ax_expected.txt'), ax, 32)
    nm.write_file(path('ay_expected.txt'), ay, 32)
    write_lines(path('nbody_params.txt'), [str(n), str(eps2)])


# Svaki fajl ima svoje seme slucajnih brojeva, pa ne zavisi od ostalih.
FILES = (('pair_vectors', pair_vectors, 1), ('format_vectors', format_vectors, 2),
         ('lane_vectors', lane_vectors, 3), ('accel_cases', accel_cases, 4))


def main():
    args = sys.argv[1:]
    here = os.path.dirname(os.path.abspath(__file__))
    out = args[0] if args else os.path.join(here, '..', 'tb', 'vektori')
    os.makedirs(out, exist_ok=True)

    for name, make, seed in FILES:
        lines = make(np.random.default_rng([2627, seed]))
        write_lines(os.path.join(out, name + '.txt'), lines)
        print(f'{name + ".txt":24s} {len(lines):5d} redova')
    for n in (1, 2, 37, 64):                        # vrednosti koje trazi odeljak 4.8 zadatka
        write_case(os.path.join(out, f'n{n}'), n)
    print('upisano u', os.path.normpath(out))


if __name__ == '__main__':
    main()
