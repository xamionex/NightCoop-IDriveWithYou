"""Build the deterministic source ZIP for NightCoop-IDriveWithYou.

The ZIP contains source, tests, tools, packaging text and docs. It excludes
build outputs, DLLs, logs and generated artifacts.
"""
from pathlib import Path
import hashlib
import json
import zipfile

ROOT = Path(__file__).resolve().parent
OUT = ROOT / 'NightCoop-IDriveWithYou-Source-v0.3.5.zip'
INCLUDE_DIRS = ['src', 'tests', 'tools', 'cmake', 'packaging']
INCLUDE_FILES = ['CMakeLists.txt', 'README.md', 'HOW-IT-WORKS.md', 'VALIDATION.md',
                 'THIRD-PARTY.md', 'CHANGELOG.md', 'build_mod_package.py', 'build_source_zip.py']
SKIP_PARTS = {'__pycache__', 'build', 'build-mingw', 'dist', '.git'}
SKIP_SUFFIXES = {'.dll', '.pdb', '.pyc', '.zip', '.log'}


def sha256(data):
    return hashlib.sha256(data).hexdigest().upper()


def collect():
    files = {}
    for name in INCLUDE_DIRS:
        base = ROOT / name
        if not base.exists():
            continue
        for path in sorted(base.rglob('*')):
            if not path.is_file():
                continue
            if any(part in SKIP_PARTS for part in path.parts):
                continue
            if path.suffix.lower() in SKIP_SUFFIXES:
                continue
            files[path.relative_to(ROOT).as_posix()] = path.read_bytes()
    for name in INCLUDE_FILES:
        path = ROOT / name
        if path.is_file():
            files[name] = path.read_bytes()
    for name in files:
        lower = name.lower()
        if lower.endswith('.dll') or lower.endswith('.log') or '/logs/' in lower:
            raise SystemExit('Refusing to package a runtime or log file: ' + name)
    return files


def main():
    files = collect()
    manifest = [{'file': name, 'sha256': sha256(data)} for name, data in sorted(files.items())]
    files['manifest.json'] = (json.dumps(manifest, indent=2) + '\n').encode()
    sums = ''.join(f'{sha256(data)}  {name}\n' for name, data in sorted(files.items())
                   if name not in ('manifest.json', 'SHA256SUMS.txt'))
    files['SHA256SUMS.txt'] = sums.encode()

    with zipfile.ZipFile(OUT, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for name in sorted(files):
            info = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            archive.writestr(info, files[name])

    with zipfile.ZipFile(OUT) as archive:
        names = set(archive.namelist())
        if names != set(files):
            raise SystemExit('ZIP file list mismatch')
        for name, data in files.items():
            if archive.read(name) != data:
                raise SystemExit('ZIP content mismatch: ' + name)

    print('Built', OUT.name)
    print('SHA256', sha256(OUT.read_bytes()))
    print('Files', len(files))


if __name__ == '__main__':
    main()
