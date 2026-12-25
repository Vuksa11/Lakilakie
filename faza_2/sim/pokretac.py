"""
Prevodi VHDL fajlove i pokrece testbenceve u simulatoru GHDL (standard VHDL-93), uporedo na
svim jezgrima. Isti fajl koriste obe faze, a spisak testova je u run_tests.py.

Test je sestorka: (naziv, entitet, biblioteka, generici, direktorijum sa podacima, uslov), gde
je uslov tekst koji mora da se pojavi u ispisu. Test pada i ako se u ispisu pojavi GRESKA ili
upozorenje o neodredjenoj vrednosti (metavalue).

Privremeni fajlovi i ispisi testova su u sim/build, a zbirni rezultat u sim/rezultati.txt.
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

SIM = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(SIM)
BUILD = os.path.join(SIM, 'build')
VECTORS = os.path.join(ROOT, 'tb', 'vektori')
GIVEN = os.path.join(ROOT, 'hdl', 'sim_fajlovi')


def sources(directory, names):
    """Putanje fajlova faze, npr. sources('hdl', ['sqrt', 'div'])."""
    return [os.path.join(ROOT, directory, name + '.vhd') for name in names]


def run(cmd, cwd):
    p = subprocess.run(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                       errors='replace')
    return p.returncode, p.stdout


def compile_library(name, files):
    """Prevodi fajlove redom u poseban direktorijum (biblioteku)."""
    work = os.path.join(BUILD, 'lib_' + name)
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)
    for f in files:
        code, out = run(['ghdl', '-a', '--std=93', '--workdir=.', f], work)
        if code or out.strip():
            print(out)
            sys.exit(f'Greska pri prevodjenju fajla {f}')
    return work


def run_test(test, work):
    name, entity, lib, generics, data, wanted = test
    cwd = os.path.join(BUILD, name)
    shutil.rmtree(cwd, ignore_errors=True)
    os.makedirs(cwd)
    if data:                                        # test cita fajlove iz svog direktorijuma
        for f in os.listdir(data):
            if os.path.isfile(os.path.join(data, f)):
                os.symlink(os.path.join(data, f), os.path.join(cwd, f))
    start = time.time()
    code, out = run(['ghdl', '-r', '--std=93', f'--workdir={work[lib]}', entity]
                    + [f'-g{k}={v}' for k, v in generics.items()]
                    + ['--ieee-asserts=disable-at-0'], cwd)
    seconds = time.time() - start
    with open(os.path.join(cwd, 'ispis.txt'), 'w') as f:
        f.write(out)
    passed = code == 0 and re.search(wanted, out) and 'GRESKA' not in out and 'metavalue' not in out
    note = [l for l in out.splitlines() if re.search(r'REZULTAT|KRAJ|Provereno', l)]
    note = re.sub(r'^.*\(report \w+\): ', '', note[-1]) if note else 'nema zavrsne poruke'
    return name, bool(passed), seconds, note


def main(libraries, tests):
    """libraries: naziv biblioteke -> fajlovi, redom kojim se prevode; tests: spisak testova."""
    parser = argparse.ArgumentParser(description='Pokrece testove u simulatoru GHDL.')
    parser.add_argument('reci', nargs='*', help='samo testovi ciji naziv sadrzi neku od reci')
    parser.add_argument('--list', action='store_true', help='samo ispisi nazive testova')
    parser.add_argument('-j', type=int, default=os.cpu_count(), metavar='BROJ',
                        help='koliko testova radi uporedo')
    args = parser.parse_args()
    chosen = [t for t in tests if not args.reci or any(w in t[0] for w in args.reci)]
    if args.list:
        print('\n'.join(t[0] for t in chosen))
        return
    if not chosen:
        sys.exit('Nijedan test ne odgovara zadatim recima.')
    os.makedirs(BUILD, exist_ok=True)
    work = {name: compile_library(name, files) for name, files in libraries.items()}

    # najduzi testovi (prema prethodnom pokretanju) idu prvi, da na kraju ne ostane jedan dug
    times_file = os.path.join(BUILD, 'trajanje.json')
    times = json.load(open(times_file)) if os.path.exists(times_file) else {}
    print(f'prevedeno; testova: {len(chosen)}, uporedo: {args.j}', flush=True)
    start = time.time()
    results = {}
    with ThreadPoolExecutor(args.j) as pool:
        jobs = [pool.submit(run_test, t, work)
                for t in sorted(chosen, key=lambda t: -times.get(t[0], 1e9))]
        for job in as_completed(jobs):
            name, passed, seconds, note = job.result()
            times[name] = seconds
            results[name] = f"{'OK    ' if passed else 'GRESKA'} {name:34s} {seconds:6.1f} s  {note}"
            print(results[name], flush=True)
    with open(times_file, 'w') as f:
        json.dump(times, f)
    lines = [results[t[0]] for t in chosen]
    failed = [l for l in lines if not l.startswith('OK')]
    lines.append(f'UKUPNO: {len(chosen) - len(failed)} od {len(chosen)} testova proslo, '
                 f'{time.time() - start:.0f} s')
    print(lines[-1])
    if not args.reci:
        with open(os.path.join(SIM, 'rezultati.txt'), 'w') as f:
            f.write('\n'.join(lines) + '\n')
    sys.exit(1 if failed else 0)
