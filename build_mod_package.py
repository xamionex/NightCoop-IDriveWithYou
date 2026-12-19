"""Build the runtime package for NightCoop-IDriveWithYou.

This script does not compile anything. Build the RED4ext plugin first, then
pass its DLL path with --plugin-dll. The output is a release ZIP and is not a
repository file.
"""
from pathlib import Path
import argparse
import hashlib
import json
import shutil
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parent
CET_SRC = ROOT / 'src/cet/NightCoopIDriveWithYou'
R6_SRC = ROOT / 'src/r6/scripts/NightCoopIDriveWithYou'
PACKAGING = ROOT / 'packaging'
PACKAGE_PREFIX = 'EulaliaWorks NightCoop-IDriveWithYou-v'
PLUGIN_NAME = 'NightCoopIDriveWithYou'
PLUGIN_FOLDER = 'red4ext/plugins/' + PLUGIN_NAME
CET_FOLDER = 'bin/x64/plugins/cyber_engine_tweaks/mods/' + PLUGIN_NAME
CET_FILES = ['init.lua', 'protocol.lua', 'priority.lua', 'config.lua']
R6_FOLDER = 'r6/scripts/' + PLUGIN_NAME
R6_FILES = ['NightCoopIDriveWithYouShare.reds']
DOCS = ['README.md', 'HOW-IT-WORKS.md', 'VALIDATION.md', 'THIRD-PARTY.md', 'CHANGELOG.md']
DEFAULT_VERSION = '0.4.4'


def sha256(data):
    return hashlib.sha256(data).hexdigest().upper()


def copy_file(source, target):
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(source, target)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--plugin-dll', type=Path, required=True,
                        help='built NightCoopIDriveWithYou.dll')
    parser.add_argument('--output', type=Path,
                        help='output ZIP; default dist/NightCoop-IDriveWithYou-vVERSION.zip')
    parser.add_argument('--version', default=DEFAULT_VERSION)
    args = parser.parse_args()

    if not args.plugin_dll.is_file():
        raise SystemExit('plugin DLL not found: ' + str(args.plugin_dll))

    version = args.version
    package_name = PACKAGE_PREFIX + version
    output = args.output or ROOT / 'dist' / ('NightCoop-IDriveWithYou-v' + version + '.zip')

    with tempfile.TemporaryDirectory(prefix='idwy-') as temporary:
        package = Path(temporary)
        payload = package / 'payload'

        copy_file(args.plugin_dll, payload / PLUGIN_FOLDER / (PLUGIN_NAME + '.dll'))
        for name in CET_FILES:
            copy_file(CET_SRC / name, payload / CET_FOLDER / name)
        for name in R6_FILES:
            copy_file(R6_SRC / name, payload / R6_FOLDER / name)

        values = {'version': version}
        (package / 'README.txt').write_text(
            (PACKAGING / 'README.txt').read_text().format(**values), encoding='utf-8')
        (package / 'INSTALLATION.md').write_text(
            (PACKAGING / 'INSTALLATION.md').read_text().format(**values), encoding='utf-8')
        for name in DOCS:
            copy_file(ROOT / name, package / name)

        payload_files = sorted(path for path in payload.rglob('*') if path.is_file())
        payload_rel = [path.relative_to(payload).as_posix() for path in payload_files]

        manifest = {
            'package': package_name,
            'version': version,
            'files': {rel: sha256(path.read_bytes()) for rel, path in zip(payload_rel, payload_files)},
            'game': '2.51',
            'nightcoop': '0.2.3-beta',
            'equipment_ex_bridge': 'optional',
            'plugin': version,
            'protocol': 4,
            'shared_state_key': 'share_driver_seat',
            'requires': ['RED4ext', 'Cyber Engine Tweaks', 'NightCoop 0.2.3-beta'],
            'nightcoop_dll_patch': False,
            'compiled': True,
            'live_tested': False,
        }
        (package / 'MANIFEST.json').write_text(json.dumps(manifest, indent=2) + '\n', encoding='utf-8')

        info = package / 'fomod' / 'info.xml'
        info.parent.mkdir(parents=True, exist_ok=True)
        info.write_text(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<fomod>\n'
            f'  <Name>{package_name}</Name>\n'
            '  <Author>EulaliaWorks</Author>\n'
            f'  <Version>{version}</Version>\n'
            '</fomod>\n', encoding='utf-8')

        config = [
            '<?xml version="1.0" encoding="utf-8"?>',
            '<config xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
            'xsi:noNamespaceSchemaLocation="http://qconsulting.ca/fo3/ModConfig5.0.xsd">',
            f'  <moduleName>{package_name}</moduleName>',
            '  <requiredInstallFiles>',
        ]
        for rel in payload_rel:
            source = 'payload\\' + rel.replace('/', '\\')
            destination = rel.replace('/', '\\')
            config.append(f'    <file source="{source}" destination="{destination}" priority="0" />')
        config += [
            '  </requiredInstallFiles>',
            '</config>',
            '',
        ]
        (package / 'fomod' / 'ModuleConfig.xml').write_text('\n'.join(config), encoding='utf-8')

        output.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(output, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
            for path in sorted(path for path in package.rglob('*') if path.is_file()):
                relative = path.relative_to(package).as_posix()
                entry = zipfile.ZipInfo(relative, date_time=(1980, 1, 1, 0, 0, 0))
                entry.compress_type = zipfile.ZIP_DEFLATED
                entry.external_attr = 0o644 << 16
                archive.writestr(entry, path.read_bytes())

        with zipfile.ZipFile(output) as archive:
            names = set(archive.namelist())
            for rel, digest in manifest['files'].items():
                if sha256(archive.read('payload/' + rel)) != digest:
                    raise SystemExit('payload hash mismatch: ' + rel)
            for required in ['fomod/info.xml', 'fomod/ModuleConfig.xml', 'MANIFEST.json']:
                if required not in names:
                    raise SystemExit('missing package file: ' + required)

    print('Built', output)
    print('SHA256', sha256(output.read_bytes()))
    print('Payload files', len(payload_files))


if __name__ == '__main__':
    main()
