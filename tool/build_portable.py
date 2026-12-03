"""Package the Windows x64 release and its runtime into a single EXE."""

import argparse
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
RUNNER = ROOT / 'build/windows/x64/runner'
MAGIC = b'RIFTEXE1'


def visual_cpp_runtime():
    vswhere = Path(os.environ['ProgramFiles(x86)']) / 'Microsoft Visual Studio/Installer/vswhere.exe'
    tools = subprocess.check_output([
        str(vswhere), '-latest', '-products', '*',
        '-requires', 'Microsoft.VisualStudio.Component.VC.Tools.x86.x64',
        '-property', 'installationPath', '-utf8',
    ], encoding='utf-8').strip()
    root = Path(tools) / 'VC/Redist/MSVC'
    versions = [p for p in root.iterdir() if p.is_dir() and re.fullmatch(r'\d+(\.\d+)+', p.name)]
    versions.sort(key=lambda p: tuple(map(int, p.name.split('.'))), reverse=True)
    for version in versions:
        for directory in sorted((version / 'x64').glob('Microsoft.VC*.CRT'), reverse=True):
            dlls = sorted(directory.glob('*.dll'))
            if {'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll'} <= {p.name for p in dlls}:
                return dlls
    raise SystemExit('Visual C++ x64 redistributable files are missing from Visual Studio.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--skip-build', action='store_true', help='use the existing Flutter release')
    parser.add_argument('--output', type=Path, help='path for the portable EXE')
    args = parser.parse_args()
    if os.name != 'nt':
        parser.error('Windows x64 build tools are required')
    if not args.skip_build:
        subprocess.run(['flutter.bat', 'build', 'windows', '--release'], cwd=ROOT, check=True)

    version = re.search(r'^version: ([^+\s]+)', (ROOT / 'pubspec.yaml').read_text(encoding='utf-8'), re.M)[1]
    output = (args.output or ROOT / 'build/releases' / version / 'riftborn.exe').resolve()
    release = RUNNER / 'Release'
    resources = RUNNER / 'riftborn.dir/Release/Runner.res'
    if output.suffix.lower() != '.exe' or output.is_relative_to(release):
        parser.error('output must be an EXE outside the Flutter Release directory')
    for required in (release / 'riftborn.exe', release / 'flutter_windows.dll',
                     release / 'data/app.so', resources):
        if not required.is_file():
            raise SystemExit(f'Incomplete Flutter release: {required}')

    files = {p.relative_to(release).as_posix(): p for p in sorted(release.rglob('*')) if p.is_file()}
    files.update((p.name, p) for p in visual_cpp_runtime())
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='riftborn-package-', dir=output.parent) as temporary:
        launcher = Path(temporary) / 'riftborn.exe'
        subprocess.run([
            'rustc', '--edition=2021', '--target=x86_64-pc-windows-msvc',
            '-C', 'target-feature=+crt-static', '-C', 'opt-level=3',
            '-C', f'link-arg={resources}',
            str(ROOT / 'tool/portable_launcher.rs'), '-o', str(launcher),
        ], check=True)
        with launcher.open('ab') as package:
            start = package.tell()
            package.write(struct.pack('<I', len(files)))
            for name, path in files.items():
                name = name.encode('utf-8')
                package.write(struct.pack('<HQ', len(name), path.stat().st_size))
                package.write(name)
                with path.open('rb') as source:
                    shutil.copyfileobj(source, package)
            package.write(struct.pack('<Q8s', start, MAGIC))
        launcher.replace(output)
    print(output)


if __name__ == '__main__':
    main()
