#!/usr/bin/env python3
"""
Testovi faze 2: osnovni sistem sa datim omotacem, paralelni procesni lanci i integracija u
hardveru. Koren, deljenje i moduli jednog lanca imaju svoje testove u fazi 1.

    python3 run_tests.py                     svi testovi
    python3 run_tests.py integrator p4       samo testovi ciji naziv sadrzi neku od reci
    python3 run_tests.py --list              spisak testova

Potreban je samo GHDL.
"""
import os

from pokretac import GIVEN, VECTORS, main, sources

# redosled prevodjenja: paketi, zatim moduli od najjednostavnijih ka vrhu
ACCEL = ['nbody_pkg', 'nbody_arch_pkg', 'delay_line', 'sqrt', 'div', 'distance_pipeline',
         'reciprocal_pipeline', 'contribution_pipeline', 'nbody_accumulator', 'nbody_formatter',
         'nbody_lane', 'nbody_controller', 'nbody_read_delay', 'nbody_distributor',
         'nbody_input_manager', 'nbody_output_manager', 'nbody_accel']
INTEGRATION = ['nbody_integ_pkg', 'kick_drift_pipeline', 'nbody_block_buffer', 'nbody_integrator',
               'nbody_sim_controller', 'nbody_memory_manager']
GIVEN_TB = ['nbody_bd_wrapper', 'RAM_definitions_PK', 'body_ram', 'nbody_tb']
TB = ['tb_pkg', 'tb_delay', 'nbody_controller_tb', 'nbody_distributor_tb', 'nbody_input_manager_tb',
      'nbody_output_manager_tb', 'nbody_accel_full_tb', 'kick_drift_pipeline_tb',
      'nbody_block_buffer_tb', 'nbody_integrator_tb', 'nbody_sim_controller_tb',
      'nbody_memory_manager_tb', 'bram_model', 'nbody_wrapper_tb']
OK = r'REZULTAT: OK'


def tests():
    t = []

    # --- osnovni sistem: dati testbench i dati omotac (podrazumevano je jedan lanac)
    t.append(('dati_nbody_tb_n64_original', 'nbody_tb', 'osnovni', {}, GIVEN,
              r'N = 64, upisa: 64, gresaka: 0'))
    for n, case in ((1, 'int_n1_k1'), (2, 'int_n2_k3'), (37, 'int_n37_k1'), (64, 'int_n64_k1')):
        t.append((f'dati_nbody_tb_n{n}', 'nbody_tb', 'osnovni', {}, os.path.join(VECTORS, case),
                  rf'N = {n}, upisa: {n}, gresaka: 0'))
    for n in (37, 64):
        t.append((f'dati_omotac_n{n}', 'nbody_wrapper_tb', 'osnovni', {},
                  os.path.join(VECTORS, f'int_n{n}_k1'), OK))

    # --- paralelni lanci: moduli koji zavise od broja lanaca, pa ceo akcelerator
    for p, a in ((3, 5), (8, 5), (16, 4)):
        t.append((f'nbody_controller_tb_p{p}', 'nbody_controller_tb', 'osnovni',
                  {'G_P': p, 'G_ADDR_BW': a}, None, OK))
    for entity, lanes in (('nbody_distributor_tb', (4, 16)), ('nbody_input_manager_tb', (3, 16)),
                          ('nbody_output_manager_tb', (4, 16))):
        for p in lanes:
            t.append((f'{entity}_p{p}', entity, 'osnovni', {'G_P': p}, None, OK))
    for p in (1, 2, 3, 4, 8, 16):
        for s in ('false', 'true'):
            if p > 1 or s == 'false':
                kind = 'sistolicki' if s == 'true' else 'razvodjenje'
                t.append((f'akcelerator_p{p}_{kind}', 'nbody_accel_full_tb', 'osnovni',
                          {'G_P': p, 'G_SYSTOLIC': s}, VECTORS, OK))

    # --- integracija: pojedinacni moduli
    for name in ('kick_drift_pipeline_tb', 'nbody_memory_manager_tb'):
        t.append((name, name, 'osnovni', {}, VECTORS, OK))
    for b in (1, 5, 16):
        t.append((f'nbody_block_buffer_tb_b{b}', 'nbody_block_buffer_tb', 'osnovni',
                  {'G_BLOCK_SIZE': b}, None, OK))
    for b in (1, 4, 16, 64):
        t.append((f'nbody_integrator_tb_b{b}', 'nbody_integrator_tb', 'osnovni',
                  {'G_BLOCK_SIZE': b}, VECTORS, OK))
    for c in ('false', 'true'):
        t.append((f'nbody_sim_controller_tb_spojen_{c}', 'nbody_sim_controller_tb', 'osnovni',
                  {'G_COMBINED_PASS': c}, None, OK))

    # --- integracija: ceo sistem sa prosirenim omotacem
    for case, p, s, b, c in (('int_n1_k1', 1, 'false', 16, 'false'),
                             ('int_n2_k3', 4, 'false', 16, 'false'),
                             ('int_n37_k1', 1, 'false', 16, 'false'),
                             ('int_n37_k8', 4, 'false', 16, 'false'),
                             ('int_n37_k8', 8, 'true', 16, 'true'),
                             ('int_n64_k1', 3, 'true', 8, 'false'),
                             ('int_n64_k8', 4, 'true', 16, 'false'),
                             ('int_izlazak', 2, 'false', 16, 'false'),
                             ('int_izlazak', 4, 'true', 5, 'true')):
        kind = ('_sist' if s == 'true' else '') + ('_spojen' if c == 'true' else '')
        t.append((f'sistem_{case}_p{p}{kind}', 'nbody_int_tb', 'integracija',
                  {'G_P': p, 'G_SYSTOLIC': s, 'G_BLOCK_SIZE': b, 'G_COMBINED_PASS': c,
                   'G_WORDS': 1024 if case == 'int_n1_k1' else 128},
                  os.path.join(VECTORS, case), r'gresaka: 0, taktova'))
    return t


if __name__ == '__main__':
    # dve biblioteke, jer dati i prosireni omotac imaju isti naziv entiteta
    main({'osnovni': sources('hdl', ACCEL + INTEGRATION + GIVEN_TB) + sources('tb', TB),
          'integracija': sources('hdl', ACCEL + INTEGRATION)
                         + sources('hdl_integracija', ['nbody_bd_wrapper'])
                         + sources('tb', ['bram_model', 'nbody_int_tb'])}, tests())
