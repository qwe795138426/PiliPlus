"""Fail closed on cross-lane inputs, missing tests, signing, identity or ABI drift."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import zipfile

from deps import check, digest

PLANS = {
    'ci/piliplus-android-ink-finder116': ('59488e98069fedfbe9a932cf7f164c81b5199c6bd3b8825fe7993f9b8dd6792b', {
        'visual_5681/search_dense': 5, 'visual_5681/search_flow': 26,
        'visual_5681/recommend_flow': 5, 'pages/rcmd/navigation_scroll': 16,
        'visual_5681/discovery': 23, 'visual_5681/library': 5,
        'visual_5681/foundation': 11, 'visual_5681/playback': 18,
        'visual_5681/reply_narrow': 7,
    }),
}
CI_FILES = {'.github/workflows/pili-5695.yml', '.ci/pili5695/bootstrap.sh',
            '.ci/pili5695/deps.py', '.ci/pili5695/checks.py'}
APP = Path('android/app/build.gradle.kts')
WRAPPER = Path('android/gradle/wrapper/gradle-wrapper.properties')
COUNTS = Path('tmp/visual-5681/counts.json')


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def identity():
    env = os.environ
    check(env.get('GITHUB_ACTIONS') == 'true' and env['GITHUB_REPOSITORY'] == 'qwe795138426/PiliPlus'
          and env['GITHUB_EVENT_NAME'] == 'push' and env['GITHUB_REF_TYPE'] == 'branch', 'unexpected origin')
    check(output('git', 'rev-parse', 'HEAD') == env['GITHUB_SHA'], 'wrong checkout')
    return PLANS[env['GITHUB_REF_NAME']]


def fingerprint(files):
    check(CI_FILES <= files and not any(Path(p).is_symlink() for p in files), 'invalid inputs')
    return digest(''.join(f'{digest(Path(p).read_bytes())}  {p}\n' for p in sorted(files - CI_FILES)).encode())


def inputs(expected):
    paths = set(output('git', 'ls-files', '-z').rstrip('\0').split('\0'))
    check(fingerprint(paths) == expected, 'lane input mismatch')
    check(not Path('android/key.properties').exists(), 'unexpected signing config')
    fixture = Path('test/visual_5681/reply_narrow_test.dart').read_text()
    source = Path('lib/pages/video/reply_reply/view.dart').read_text()
    for name in ('buildPage', 'sort header'):
        code = fixture.split(f'// BEGIN extracted production {name}\n', 1)[1]
        code, end, _ = code.partition(f'// END extracted production {name}')
        check(end and code.strip() and code in source, f'reply fixture drift: {name}')
    print('Verified', len(paths) - len(CI_FILES), 'inputs:', expected)


def sdk():
    info = json.loads((Path(os.environ['RUNNER_TEMP']) / 'flutter-version.json').read_text())
    check(info['frameworkRevision'] == 'fd84ba6db81a704a5cc59ea539c3ecc244c930b3'
          and info['frameworkVersion'] == '3.50.4' and info['dartSdkVersion'].split()[0] == '3.14.4', 'toolchain mismatch')
    print(info['frameworkRevision'], info['dartSdkVersion'], info['engineRevision'])


def count_events(events, expected):
    seen = set()
    done = []
    for event in events:
        if event['type'] == 'testDone':
            check(event['result'] == 'success' and not event['skipped'], 'failed/skipped test')
            if not event['hidden']:
                check(event['testID'] not in seen, 'duplicate result')
                seen.add(event['testID'])
        if event['type'] == 'done':
            done.append(event['success'])
    check(done == [True] and len(seen) == expected, f'expected {expected}, got {len(seen)}; done={done}')
    return len(seen)


def tests(plan):
    counts = {}
    for name, expected in plan.items():
        report = Path(os.environ['RUNNER_TEMP']) / (Path(name).name + '.jsonl')
        check(not report.exists(), 'stale report')
        path = f'test/{name}_test.dart'
        print(f'::group::{path} ({expected})', flush=True)
        result = subprocess.run(['flutter', '--no-version-check', 'test', '--no-pub', '-j', '1', '-r', 'expanded',
                                 '--file-reporter', f'json:{report}', path])
        print('::endgroup::', flush=True)
        try:
            result.check_returncode()
            with report.open() as stream:
                counts[name] = count_events((json.loads(line) for line in stream if line.strip()), expected)
        except (OSError, ValueError, KeyError, subprocess.CalledProcessError, SystemExit) as error:
            print(f'::error::{path}: {error}', flush=True)
    COUNTS.parent.mkdir(parents=True, exist_ok=True)
    COUNTS.write_text(json.dumps(counts, indent=2) + '\n')
    check(counts == plan, 'incomplete test set; no build')
    check_captures(COUNTS.parent)
    print('Passed:', sum(counts.values()), counts)


def check_captures(folder):
    modes = ('light', 'dark', 'oled')
    required = {f'forward-{mode}-{w}{suffix}.png': (w, h)
                for mode in modes for w, h in ((320, 680), (680, 320))
                for suffix in ('', '-saved')}
    for w, scale, original in [(320, 16, 'dark'), (390, 13, 'oled'), (520, 10, 'light')]:
        for mode in modes:
            search = f'search-flow-{w}' if mode == original else f'byline-{mode}-{w}-{scale}'
            required[search + '.png'] = (w, 780)
            tag = f'playback-ink-{mode}-{w}'
            idle = tag + '-idle.png'
            press = 'playback-pressed.png' if (mode, w) == ('oled', 320) else tag + '-pressed.png'
            required[idle] = required[press] = (w, 680)
            # The widget test also checks visible ink outside the icon and full release.
            check((folder / idle).is_file() and (folder / press).is_file()
                  and (folder / idle).read_bytes() != (folder / press).read_bytes(),
                  f'missing or identical ink states: {tag}')
    for tag, w in [('byline-dark-320-10', 320), ('byline-oled-390-10', 390),
                   ('byline-light-520-16', 520), ('search-150-520', 520)]:
        required[tag + '.png'] = (w, 780)
    images = {p.name for p in folder.glob('*.png')}
    check(len(images) == 118 and sum(p.startswith('reply-narrow-') for p in images) == 7
          and required.keys() <= images, 'incomplete ink captures')
    for name, size in required.items():
        with (folder / name).open('rb') as stream:
            header = stream.read(24)
        check(header[:8] == b'\x89PNG\r\n\x1a\n' and
              (int.from_bytes(header[16:20]), int.from_bytes(header[20:24])) == size,
              f'wrong viewport: {name}')


def version_code():
    check(output('git', 'rev-parse', '--is-shallow-repository') == 'false', 'full history required')
    code = int(output('git', 'rev-list', '--count', 'HEAD'))
    check(5695 < code <= 2100000000, 'not an upgrade from 5695')
    return code


def unsigned():
    # Remove the full key reader and signing DSL only from the runner copy.
    check(digest(APP.read_bytes()) == '2808903b4f9de0e9578787b40399306810d26e40255eeb4a15475bd39712de05',
          'unexpected Android configuration')
    text = APP.read_text().replace('import org.jetbrains.kotlin.konan.properties.Properties\n', '')
    text = text[:text.index('    val keyProperties =')] + text[text.index('    buildFeatures {'):]
    text = text[:text.index('        all {')] + text[text.index('        release {'):]
    check(not re.search('key.properties|keyProperties|signingConfig|storePassword|keyPassword|keyAlias', text),
          'unexpected signing path')
    APP.write_text(text)
    check('distributionSha256Sum' not in WRAPPER.read_text(), 'wrapper changed')
    with WRAPPER.open('a') as stream:
        stream.write('\ndistributionSha256Sum=a3c4ba4aca8f0075688b9c5b18939fd28e8cb4357c227da5c1d9f38343791439\n')


def inspect_apk(path):
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        check(len(set(names)) == len(names) and z.testzip() is None, 'duplicate or corrupt entries')
        check(not any(re.match(r'META-INF/.*\.(SF|RSA|DSA|EC)$', n, re.I) for n in names), 'v1 signature')
        with path.open('rb') as file:
            file.seek(z.start_dir - 16)
            check(file.read(16) != b'APK Sig Block 42', 'APK signing block')
        native = sorted(n for n in names if n.startswith('lib/') and not n.endswith('/'))
        check({'lib/arm64-v8a/libapp.so', 'lib/arm64-v8a/libflutter.so'} <= set(native), 'missing AOT/engine')
        for n in native:
            check(re.fullmatch(r'lib/arm64-v8a/[^/]+\.so', n), 'non-ARM64 entry')
            with z.open(n) as lib:
                header = lib.read(20)
            check(header[:6] == b'\x7fELF\x02\x01' and header[18:20] == b'\xb7\x00', 'not ELF64 AArch64')
        return native


def receipt(expected, plan):
    check(json.loads(COUNTS.read_text()) == plan, 'missing counts')
    outputs = list(Path('build/app/outputs/flutter-apk').glob('*.apk'))
    check(len(outputs) == 1 and outputs[0].name == 'app-arm64-v8a-release.apk', 'unexpected output')
    apk = outputs[0]
    tools = Path(os.environ['ANDROID_HOME'])/'build-tools/37.0.0'
    code = version_code()
    native = inspect_apk(apk)
    subprocess.run([tools/'zipalign', '-c', '4', apk], check=True)
    verify = subprocess.run([tools/'apksigner', 'verify', '--verbose', apk], text=True, capture_output=True)
    check(verify.returncode == 1 and 'DOES NOT VERIFY' in verify.stdout + verify.stderr, 'signed or unverifiable')
    meta = output(tools/'aapt2', 'dump', 'badging', apk)
    check(f"name='com.example.piliplus' versionCode='{code}' versionName='2.2.2-dafeiyu'" in meta
          and "native-code: 'arm64-v8a'" in [line.strip() for line in meta.splitlines()]
          and 'application-debuggable' not in meta and "minSdkVersion:'24'" in meta and "targetSdkVersion:'37'" in meta,
          'unexpected package, SDK, version or debuggability')
    sha = os.environ['GITHUB_SHA']
    delivery = Path(os.environ['RUNNER_TEMP'])/'delivery'
    delivery.mkdir()
    out = delivery/f'PiliPlus-{code}-arm64-v8a-unsigned.apk'
    shutil.copyfile(apk, out)
    with out.open('rb') as stream:
        checksum = hashlib.file_digest(stream, 'sha256').hexdigest()
    data = {'repo': os.environ['GITHUB_REPOSITORY'], 'branch': os.environ['GITHUB_REF_NAME'], 'commit': sha,
            'tree': output('git', 'rev-parse', 'HEAD^{tree}'), 'run': os.environ['GITHUB_RUN_ID'],
            'attempt': os.environ['GITHUB_RUN_ATTEMPT'], 'input_sha256': expected, 'passed': plan,
            'version_code': code, 'zipalign_4': True, 'package': meta.splitlines()[0], 'abi': 'arm64-v8a', 'libraries': native, 'signed': False,
            'gradle_overlay': {str(p): digest(p.read_bytes()) for p in [APP, WRAPPER]},
            'apk_sha256': checksum}
    rec = delivery/'receipt.json'
    rec.write_text(json.dumps(data, indent=2) + '\n')
    sums = f"{data['apk_sha256']}  {out.name}\n{digest(rec.read_bytes())}  {rec.name}\n"
    (delivery/'SHA256SUMS').write_text(sums)
    print(sha, data['tree'], data['abi'], sums, sep='\n')
    with open(os.environ['GITHUB_STEP_SUMMARY'], 'a') as summary:
        summary.write(f"Unsigned ARM64 / {sum(plan.values())} passed / `{sha}`\n\n```\n{sums}```\n")


if __name__ == '__main__':
    expected, plan = identity()
    print('Full-history versionCode:', version_code())
    {'inputs': lambda: inputs(expected), 'sdk': sdk, 'tests': lambda: tests(plan),
     'unsigned': unsigned, 'receipt': lambda: receipt(expected, plan)}[sys.argv[1]]()
