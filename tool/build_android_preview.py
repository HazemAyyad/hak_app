"""Build a snapshot of this working tree on F:, keeping source and Git on C:.

Uses existing Flutter/Android installations and signing settings. It neither
publishes nor installs the APK. A manifest binds the artifact to its inputs.
"""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import uuid

ROOT = Path(__file__).resolve().parents[1]


def git(*args):
    return subprocess.check_output(['git', *args], cwd=ROOT).decode('utf-8').strip()


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as source:
        for block in iter(lambda: source.read(1024 * 1024), b''):
            h.update(block)
    return h.hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output-root', type=Path, default=Path('F:/haq-app-build-cache'))
    parser.add_argument('--flutter-root', type=Path, default=Path('C:/src/flutter'))
    parser.add_argument('--prepare-only', action='store_true')
    parser.add_argument('--offline', action='store_true')
    parser.add_argument('--mode', choices=['release', 'profile', 'debug'], default='release')
    parser.add_argument('--auth-config', type=Path, help='Local JSON containing public OAuth SDK identifiers only')
    args = parser.parse_args()
    auth_config = args.auth_config or ROOT / '.local/auth-dart-defines.json'
    auth_defines = None
    if auth_config.is_file():
        auth_defines = json.loads(auth_config.read_text(encoding='utf-8'))
        public_keys = {'HAQ_GOOGLE_WEB_CLIENT_ID', 'HAQ_GOOGLE_IOS_CLIENT_ID',
                       'HAQ_FACEBOOK_APP_ID', 'HAQ_FACEBOOK_CLIENT_TOKEN'}
        if (not isinstance(auth_defines, dict) or not auth_defines or
                set(auth_defines) - public_keys or
                any(not isinstance(value, str) or not value.strip() for value in auth_defines.values())):
            parser.error('Auth config must contain nonempty public OAuth identifiers only; never server secrets')
    elif args.auth_config:
        parser.error('Auth config file does not exist')
    output_root = args.output_root.resolve()
    if output_root == ROOT or output_root.is_relative_to(ROOT):
        parser.error('Output root must be outside the source checkout')
    run = output_root / 'preview' / (datetime.now().strftime('%Y%m%d-%H%M%S-') + uuid.uuid4().hex[:8])
    source = run / 'source'
    source.mkdir(parents=True)
    files = sorted(set(subprocess.check_output(
        ['git', 'ls-files', '-z', '--cached', '--others', '--exclude-standard'], cwd=ROOT,
    ).decode('utf-8').strip('\0').split('\0')))
    inputs = {}
    for name in files:
        relative = Path(name)
        original = ROOT / relative
        if not original.is_file():
            continue  # Locally deleted tracked files stay deleted in the snapshot.
        if not original.resolve().is_relative_to(ROOT) or relative.is_absolute():
            raise ValueError('Source path escapes checkout: ' + name)
        if relative.parts[0] in {'.git', '.dart_tool', 'build'}:
            continue
        target = source / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(original, target)
        inputs[name] = digest(target)
    # Firebase's Android client configuration may be locally ignored. Preserve
    # the existing build's behavior without copying signing or environment files.
    firebase = ROOT / 'android/app/google-services.json'
    if firebase.is_file() and 'android/app/google-services.json' not in inputs:
        target = source / 'android/app/google-services.json'
        shutil.copyfile(firebase, target)
        inputs['android/app/google-services.json'] = digest(target)
    auth_target = None
    if auth_defines is not None:
        auth_target = source / '.local/auth-dart-defines.json'
        auth_target.parent.mkdir(parents=True, exist_ok=True)
        auth_target.write_text(json.dumps(auth_defines, indent=2), encoding='utf-8')
        inputs['.local/auth-dart-defines.json'] = digest(auth_target)
    # Bound this isolated build's memory so Android compilation can coexist
    # with the editor and tests on a 16 GB workstation. Source config is intact.
    gradle = source / 'android/gradle.properties'
    build_overrides = {
        'org.gradle.jvmargs': '-Xmx4G -XX:MaxMetaspaceSize=1G -XX:ReservedCodeCacheSize=256m -XX:+HeapDumpOnOutOfMemoryError',
        'org.gradle.workers.max': '2',
    }
    properties = gradle.read_text(encoding='utf-8')
    for name, value in build_overrides.items():
        pattern = r'(?m)^' + re.escape(name) + r'=.*$'
        if re.search(pattern, properties):
            properties = re.sub(pattern, name + '=' + value, properties)
        else:
            properties += '\n' + name + '=' + value + '\n'
    gradle.write_text(properties, encoding='utf-8')
    inputs['android/gradle.properties'] = digest(gradle)
    manifest = {
        'created_utc': datetime.now(timezone.utc).isoformat(),
        'source_checkout': str(ROOT), 'source_snapshot': str(source),
        'branch': git('branch', '--show-current'), 'commit': git('rev-parse', 'HEAD'),
        'source_dirty': bool(git('status', '--porcelain')),
        'input_digest': hashlib.sha256(json.dumps(inputs, sort_keys=True).encode()).hexdigest(),
        'inputs': inputs, 'mode': args.mode, 'status': 'prepared',
        'build_overrides': build_overrides,
        'auth_define_names': sorted(auth_defines or {}),
    }
    manifest_path = run / 'manifest.json'
    manifest_path.write_text(json.dumps(manifest, indent=2), encoding='utf-8')
    print(json.dumps({'run': str(run), 'source': str(source), 'manifest': str(manifest_path)}), flush=True)
    if args.prepare_only:
        return
    flutter = [str(args.flutter_root / 'bin/cache/dart-sdk/bin/dart.exe'),
               str(args.flutter_root / 'bin/cache/flutter_tools.snapshot')]
    environment = os.environ.copy()
    temp = run / 'temp'
    temp.mkdir()
    environment.update(TMP=str(temp), TEMP=str(temp))
    commands = [flutter + ['pub', 'get', '--enforce-lockfile'] + (['--offline'] if args.offline else []),
                flutter + ['build', 'apk', '--' + args.mode, '--no-pub', '--target-platform=android-arm64']
                + (['--dart-define-from-file=' + str(auth_target)] if auth_target else [])]
    try:
        for i, command in enumerate(commands):
            print('Running ' + ('dependency restore' if i == 0 else 'Android ' + args.mode + ' build'), flush=True)
            with (run / ('dependencies.log' if i == 0 else 'build.log')).open('w', encoding='utf-8') as log:
                subprocess.run(command, cwd=source, env=environment, stdout=log, stderr=subprocess.STDOUT, check=True)
        artifact = run / ('haq-' + args.mode + '.apk')
        shutil.copyfile(source / ('build/app/outputs/flutter-apk/app-' + args.mode + '.apk'), artifact)
        manifest.update(status='built', artifact=str(artifact), artifact_sha256=digest(artifact), artifact_bytes=artifact.stat().st_size)
        print(json.dumps({key: manifest[key] for key in ['artifact', 'artifact_sha256', 'artifact_bytes']}), flush=True)
    except subprocess.CalledProcessError as error:
        manifest.update(status='failed', exit_code=error.returncode)
        raise
    finally:
        manifest_path.write_text(json.dumps(manifest, indent=2), encoding='utf-8')


if __name__ == '__main__':
    main()
