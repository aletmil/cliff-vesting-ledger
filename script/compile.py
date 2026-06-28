#!/usr/bin/env python3
'''Compile src/CliffVesting.sol with a local solc and write build artefacts.'''

import json
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'src' / 'CliffVesting.sol'
BUILD = ROOT / 'build'


def find_solc():
    solc = shutil.which('solc')
    if solc is None:
        raise SystemExit('solc not found on PATH; install solc 0.8.20 or newer')
    return solc


def compile_source(solc):
    command = [solc, '--combined-json', 'bin,abi', '--optimize', str(SOURCE)]
    result = subprocess.run(command, capture_output=True, text=True, check=False)
    if result.returncode != 0:
        raise SystemExit(result.stderr.strip() or 'solc failed')
    return json.loads(result.stdout)


def pick_contract(payload):
    contracts = payload.get('contracts', {})
    for name, body in contracts.items():
        if name.endswith(':CliffVesting'):
            return name, body
    raise SystemExit('CliffVesting not found in solc output')


def main():
    solc = find_solc()
    name, body = pick_contract(compile_source(solc))
    BUILD.mkdir(exist_ok=True)
    (BUILD / 'CliffVesting.abi').write_text(body['abi'] + '\n', encoding='utf-8')
    (BUILD / 'CliffVesting.bin').write_text(body['bin'] + '\n', encoding='utf-8')
    print('compiled ' + name + ' -> ' + str(BUILD.relative_to(ROOT)))
    return 0


if __name__ == '__main__':
    sys.exit(main())
