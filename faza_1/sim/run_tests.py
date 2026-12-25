#!/usr/bin/env python3
"""
Testovi faze 1: koren, deljenje, moduli procesnog lanca i akcelerator sa jednim lancem.

    python3 run_tests.py              svi testovi
    python3 run_tests.py lane sqrt    samo testovi ciji naziv sadrzi neku od reci
    python3 run_tests.py --list       spisak testova

Potreban je samo GHDL.
"""
import os

from pokretac import GIVEN, VECTORS, main, sources

# redosled prevodjenja: paketi, zatim moduli od najjednostavnijih ka vrhu
DESIGN = ['nbody_pkg', 'nbody_arch_pkg', 'delay_line', 'sqrt', 'div', 'distance_pipeline',
          'reciprocal_pipeline', 'contribution_pipeline', 'nbody_accumulator', 'nbody_formatter',
          'nbody_lane', 'nbody_controller', 'nbody_read_delay', 'nbody_distributor',
          'nbody_input_manager', 'nbody_output_manager', 'nbody_accel']
GIVEN_TB = ['RAM_definitions_PK', 'body_ram', 'nbody_tb', 'sqrt_tb', 'div_tb']
TB = ['tb_pkg', 'tb_delay', 'sqrt_full_tb', 'div_full_tb', 'delay_line_tb', 'distance_pipeline_tb',
      'reciprocal_pipeline_tb', 'contribution_pipeline_tb', 'nbody_accumulator_tb',
      'nbody_formatter_tb', 'nbody_lane_tb', 'nbody_controller_tb', 'nbody_read_delay_tb',
      'nbody_distributor_tb', 'nbody_input_manager_tb', 'nbody_output_manager_tb',
      'nbody_accel_full_tb']
OK = r'REZULTAT: OK'


def tests():
    t = []

    # --- dati testbencevi sa datim fajlovima
    for arch in ('true', 'false'):
        kind = 'pajplajn' if arch == 'true' else 'sekv'
        t.append((f'dati_sqrt_tb_{kind}', 'sqrt_tb', 'faza_1', {'G_PIPELINED': arch}, GIVEN,
                  r'KRAJ testa korena'))
        t.append((f'dati_div_tb_{kind}', 'div_tb', 'faza_1', {'G_PIPELINED': arch}, GIVEN,
                  r'Provereno 1000 deljenja, gresaka: 0'))
    t.append(('dati_nbody_tb_n64_original', 'nbody_tb', 'faza_1', {}, GIVEN,
              r'N = 64, upisa: 64, gresaka: 0'))
    for n in (1, 2, 37, 64):
        t.append((f'dati_nbody_tb_n{n}', 'nbody_tb', 'faza_1', {}, os.path.join(VECTORS, f'n{n}'),
                  rf'N = {n}, upisa: {n}, gresaka: 0'))

    # --- koren i deljenje: vise sirina, obe arhitekture
    for arch in ('true', 'false'):
        kind = 'pajplajn' if arch == 'true' else 'sekv'
        for i, o, f, full, rnd in ((16, 16, 8, 'true', 200), (30, 23, 8, 'false', 4000),
                                   (17, 9, 0, 'false', 2000), (9, 12, 7, 'true', 200),
                                   (1, 4, 3, 'true', 20)):
            t.append((f'sqrt_{i}_{o}_{f}_{kind}', 'sqrt_full_tb', 'faza_1',
                      {'G_IN_BW': i, 'G_OUT_BW': o, 'G_OUT_FRAC': f, 'G_PIPELINED': arch,
                       'G_EXHAUSTIVE': full, 'G_RANDOM': rnd}, None, OK))
        for n, d, q, full, rnd in ((41, 32, 32, 'false', 4000), (16, 8, 8, 'false', 3000),
                                   (24, 13, 11, 'false', 3000), (12, 16, 20, 'false', 2000),
                                   (7, 5, 5, 'true', 200)):
            t.append((f'div_{n}_{d}_{q}_{kind}', 'div_full_tb', 'faza_1',
                      {'G_DIVIDEND_BW': n, 'G_DIVISOR_BW': d, 'G_QUOT_BW': q, 'G_PIPELINED': arch,
                       'G_EXHAUSTIVE': full, 'G_RANDOM': rnd}, None, OK))

    # --- pojedinacni moduli i ceo akcelerator, sa jednim procesnim lancem
    for name in ('delay_line_tb', 'distance_pipeline_tb', 'reciprocal_pipeline_tb',
                 'contribution_pipeline_tb', 'nbody_accumulator_tb', 'nbody_formatter_tb',
                 'nbody_lane_tb', 'nbody_read_delay_tb', 'nbody_accel_full_tb'):
        t.append((name, name, 'faza_1', {}, VECTORS, OK))
    for name in ('nbody_controller_tb', 'nbody_distributor_tb', 'nbody_input_manager_tb',
                 'nbody_output_manager_tb'):
        t.append((name, name, 'faza_1', {'G_P': 1}, None, OK))
    return t


if __name__ == '__main__':
    main({'faza_1': sources('hdl', DESIGN + GIVEN_TB) + sources('tb', TB)}, tests())
