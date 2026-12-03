from pathlib import Path
import argparse
import subprocess

here = Path(__file__).resolve().parent
source = here.parents[1]
parser = argparse.ArgumentParser()
parser.add_argument('--output', required=True, type=Path)
args = parser.parse_args()
output = args.output.resolve()
output.mkdir(parents=True, exist_ok=True)
files = sorted((source / 'Nagram/Settings').glob('*.swift'))
files += sorted((source / 'Nagram/WyGramSupport/Sources').glob('*.swift'))
command = ['xcrun', 'swiftc', '-parse-as-library', '-swift-version', '5', '-warnings-as-errors',
           '-module-cache-path', str(output / 'module-cache'), *map(str, files), str(here / 'Probe.swift'),
           '-o', str(output / 'settings-migration-probe')]
result = subprocess.run(command, capture_output=True, text=True)
(output / 'compile.log').write_text(result.stdout + result.stderr)
if result.returncode:
    print(result.stderr)
    raise SystemExit(result.returncode)
result = subprocess.run([str(output / 'settings-migration-probe'), str(output / 'results.json')], capture_output=True, text=True)
(output / 'run.log').write_text(result.stdout + result.stderr)
print(result.stdout)
if result.returncode:
    print(result.stderr)
raise SystemExit(result.returncode)
