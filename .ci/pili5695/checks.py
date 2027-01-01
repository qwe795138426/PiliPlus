"""Fail closed on cross-lane inputs, missing tests, signing, identity or ABI drift."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

from deps import check, digest

REF = 'refs/heads/ci/piliplus-android-release5813'
CONTROL = Path(__file__).resolve().parents[2]
PRODUCT = '39711c3420f3c5ec5394d84b4b3397b71e19b908'
PRODUCT_TREE = 'a693b4ed556656b5b23ede62ed7a9f752e4cd089'
PARENTS = ['508377b0c3c10fcc1012f11754e3b8363a7b8633']
UPSTREAM = '948adfe5bddb566b1e4c3edebd8ae926882aa534'
UPSTREAM_REFERENCE = 'b730398380aaa00cd7672fd7fb5f45929a8449bb'
EXPECTED = '4563418bef5961ba393cb559fa1b7a0243e442ce3cc92380bdf2a85e92434feb'
# 108 non-recommendation viewports from run 52620198721 + 14 from 13ff3272.
VIEWPORTS = '6e70f0772a1478b528e503d5dd402c4aa6cf38404a2510b8fa6f8d36c1ce74c7'
VISUAL = {
    'visual_5681/search_dense': 5, 'visual_5681/search_flow': 27,
    'visual_5681/recommend_flow': 7, 'pages/rcmd/navigation_scroll': 19,
    'visual_5681/discovery': 23, 'visual_5681/library': 5,
    'visual_5681/foundation': 11, 'visual_5681/playback': 18,
    'visual_5681/reply_narrow': 7,
}
PORTRAIT_VIEWPORTS = {
    'portrait-candidate-393.png': (393, 864),
    'portrait-candidate-320-scale2.png': (320, 820),
    'portrait-candidate-320-shallow.png': (320, 820),
    'portrait-candidate-320-more.png': (320, 820),
    'portrait-candidate-landscape.png': (720, 500),
}
BEHAVIOR = {
    'pages/video/header_layout_landscape': 4,
    'pages/favorite_folder_feedback': 11,
    'integration/favorite_folder_feedback': 10,
    'integration/live_block_rcmd_overlap': 2,
    'pages/rcmd/refresh_pagination': 10,
    'pages/history_search/history_delete_race': 7,
    'pages/msg_feed_top/like_me_pagination': 12,
    'plugin/pl_player/portrait_controls': 5,
    'plugin/playback_path': 72,
    'plugin/playback_visibility': 9,
    'plugin/playback_retry': 3,
    'plugin/playback_route': 3,
    'plugin/playback_session': 7,
    'utils/accounts/refresh': 7,
    'utils/accounts/deleted_account': 12,
    'pages/login/login_lifecycle': 5,
    'pages/login/captcha_result': 2,
    'utils/download_resume': 16,
    'utils/download_representation': 13,
    'utils/download_safety': 24,
    'common/widgets/gesture/desktop_header': 1,
    'common/widgets/gesture/two_finger_double_tap_gesture_recognizer': 12,
    'common/widgets/tabbar': 1,
    'pages/player/player_bar': 1,
    'pages/live_room/interaction_session': 4,
    'tcp/package_header_guard': 6,
    'utils/font_weight': 1,
    'utils/history_item': 1,
    'utils/image_thumbnail': 1,
    'utils/player_initialization': 1,
    'utils/reply_cast': 1,
    'utils/wbi_key_cache': 1,
}
PROBES = {
    'encoding-cancel', 'stream-early-release', 'stream-paused', 'h2-early-hints',
    'h2-terminal-hints', 'login-cookie-order', 'retry-cookie-isolation', 'retry-cancel',
    'diagnostic-allowlist',
    'rotation-valid', 'rotation-foreign-cookie', 'rotation-foreign-token', 'rotation-missing',
    'rotation-duplicate', 'rotation-expired', 'retry-read', 'retry-write', 'retry-stream',
    'retry-opt-out', 'retry-redirect', 'retry-certificate',
}
PLAN = VISUAL | BEHAVIOR
CI_FILES = {'.github/workflows/pili-5695.yml', '.ci/pili5695/bootstrap.sh',
            '.ci/pili5695/deps.py', '.ci/pili5695/checks.py'}
APP = Path('android/app/build.gradle.kts')
WRAPPER = Path('android/gradle/wrapper/gradle-wrapper.properties')
COUNTS = Path('tmp/visual-5681/counts.json')


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def identity(env, event, head):
    required = {
        'GITHUB_ACTIONS': 'true', 'GITHUB_REPOSITORY': 'qwe795138426/PiliPlus',
        'GITHUB_REPOSITORY_ID': '1491139921', 'GITHUB_ACTOR_ID': '40311028',
        'GITHUB_EVENT_NAME': 'push', 'GITHUB_REF_TYPE': 'branch', 'GITHUB_REF': REF,
        'GITHUB_RUN_ATTEMPT': '1', 'GITHUB_REF_NAME': REF.removeprefix('refs/heads/'), 'GITHUB_SHA': head,
    }
    check(all(env.get(k) == v for k, v in required.items()), 'unexpected workflow identity')
    check(event['ref'] == REF and event['after'] == head and event['sender']['id'] == 40311028
          and event['created'] is True and event['forced'] is False and event['deleted'] is False,
          'expected one ordinary new branch push by owner')


def fingerprint(files):
    check(CI_FILES <= files and not any(Path(p).is_symlink() for p in files), 'invalid inputs')
    return digest(''.join(f'{digest(Path(p).read_bytes())}  {p}\n' for p in sorted(files - CI_FILES)).encode())


def inputs(expected):
    paths = set(output('git', 'ls-files', '-z').rstrip('\0').split('\0'))
    check(fingerprint(paths) == expected, 'lane input mismatch')
    check(not any(Path(p).suffix.lower() in {'.jks', '.keystore', '.p12', '.pfx', '.key', '.pem'}
                  for p in paths), 'unexpected key material')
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


def results_path():
    return Path(os.environ['RUNNER_TEMP']) / 'suite-results.json'


def tests():
    # Only suite IDs and source locations belong in public diagnostics.
    # Never stream application output, exceptions, or JSONL from account tests.
    result = subprocess.run(['dart', 'tool/network_probe.dart'], capture_output=True, text=True)
    lines = result.stdout.splitlines()
    check(result.returncode == 0 and len(lines) == len(PROBES)
          and set(lines) == {'PASS ' + name for name in PROBES}, 'offline probe failure or mismatch')
    print('Passed offline probes:', len(lines), flush=True)
    check(not results_path().exists() and not COUNTS.exists()
          and not any(COUNTS.parent.glob('*.png')), 'stale test outputs')
    counts = {}
    with tempfile.TemporaryDirectory(dir=os.environ['RUNNER_TEMP']) as tmp:
        for name, expected in PLAN.items():
            path = f'test/{name}_test.dart'
            report = Path(tmp) / (name.replace('/', '__') + '.jsonl')
            check(not report.exists(), 'stale report')
            print(f'Running {path} ({expected})', flush=True)
            result = subprocess.run(['flutter', '--no-version-check', 'test', '--no-pub', '-j', '1',
                                     '-r', 'expanded', '--file-reporter', f'json:{report}', path],
                                    text=True, capture_output=True)
            try:
                result.check_returncode()
                with report.open() as stream:
                    counts[name] = count_events((json.loads(line) for line in stream if line.strip()), expected)
                print('Passed:', name, counts[name])
            except (OSError, ValueError, KeyError, TypeError, subprocess.CalledProcessError, SystemExit):
                locations = sorted(set(re.findall(re.escape(path) + r':(\d+:\d+)',
                                                   result.stdout + '\n' + result.stderr)))
                print(f'::error::{path} failed or incomplete; test locations: {locations[:12]}', flush=True)
    COUNTS.parent.mkdir(parents=True, exist_ok=True)
    COUNTS.write_text(json.dumps({k: counts[k] for k in VISUAL if k in counts}, indent=2) + '\n')
    check(counts == PLAN, 'incomplete test set; no build')
    check_captures(COUNTS.parent)
    results_path().write_text(json.dumps({'passed': counts, 'probes': sorted(PROBES)}))
    print('Passed:', sum(counts.values()), 'Flutter tests, 122 legacy + 5 portrait captures')


def analysis():
    result = subprocess.run(['dart', 'analyze', '--format=machine', 'lib', 'test', 'tool/network_probe.dart'],
                            capture_output=True, text=True)
    totals = {'INFO': 0, 'WARNING': 0, 'ERROR': 0}
    for line in result.stdout.splitlines():
        severity = line.split('|', 1)[0]
        if severity in totals:
            totals[severity] += 1
        if severity in {'WARNING', 'ERROR'}:
            fields = line.split('|', 7)
            if len(fields) == 8:
                _, _, code, path, row, col, _, _ = fields
                relative = os.path.relpath(path)
                if (re.fullmatch(r'[A-Z0-9_]+', code) and row.isdigit() and col.isdigit()
                        and re.fullmatch(r'(?:lib|test|tool)/[\w./-]+\.dart', relative)):
                    print(severity, code, f'{relative}:{row}:{col}')
    print('Analysis:', totals)
    check(result.returncode == 0 and not totals['WARNING'] and not totals['ERROR'], 'analysis failed')


def verified_results():
    results = json.loads(results_path().read_text())
    check(results == {'passed': PLAN, 'probes': sorted(PROBES)}, 'incomplete suite receipt')
    check(json.loads(COUNTS.read_text()) == VISUAL, 'missing visual counts')
    return results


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
    images = sorted(folder.glob('*.png'))
    manifest, portrait = [], {}
    for image in images:
        with image.open('rb') as stream:
            header = stream.read(24)
        check(header[:8] == b'\x89PNG\r\n\x1a\n' and header[12:16] == b'IHDR', 'bad PNG')
        size = int.from_bytes(header[16:20]), int.from_bytes(header[20:24])
        if image.name in PORTRAIT_VIEWPORTS:
            portrait[image.name] = size
            continue
        if image.name in required:
            check(required[image.name] == size, 'wrong viewport')
        manifest.append(f'{image.name} {size[0]}x{size[1]}\n')
    check(len(manifest) == 122 and digest(''.join(manifest).encode()) == VIEWPORTS,
          'unexpected legacy capture names or sizes')
    check(portrait == PORTRAIT_VIEWPORTS, 'missing or wrong portrait viewport')


def version_code():
    check(output('git', 'rev-parse', '--is-shallow-repository') == 'false', 'full history required')
    code = int(output('git', 'rev-list', '--count', 'HEAD'))
    check(code == 5813 and output('git', 'rev-parse', 'HEAD') == PRODUCT
          and output('git', 'rev-parse', 'HEAD^{tree}') == PRODUCT_TREE
          and output('git', 'show', '-s', '--format=%P', 'HEAD').split() == PARENTS
          and output('git', 'show', '-s', '--format=%ct', 'HEAD') == '1798828669', 'unexpected product')
    return code


def unsigned():
    verified_results()
    subprocess.run(['git', 'diff', '--exit-code', '--quiet', 'HEAD'], check=True)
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


def receipt():
    results = verified_results()
    check_captures(COUNTS.parent)
    outputs = list(Path('build/app/outputs/flutter-apk').glob('*.apk'))
    check(len(outputs) == 1 and outputs[0].name == 'app-arm64-v8a-release.apk', 'unexpected output')
    apk = outputs[0]
    check(0 < apk.stat().st_size <= 32 * 1024 * 1024, 'APK exceeds single-artifact size envelope')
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
    sha = output('git', 'rev-parse', 'HEAD')
    delivery = Path(os.environ['RUNNER_TEMP'])/'delivery'
    delivery.mkdir()
    out = delivery/f'PiliPlus-{code}-arm64-v8a-unsigned.apk'
    shutil.copyfile(apk, out)
    with out.open('rb') as stream:
        checksum = hashlib.file_digest(stream, 'sha256').hexdigest()
    data = {'repo': os.environ['GITHUB_REPOSITORY'], 'control_branch': os.environ['GITHUB_REF_NAME'],
            'control_commit': os.environ['GITHUB_SHA'], 'control_tree': output('git', '-C', CONTROL, 'rev-parse', 'HEAD^{tree}'),
            'commit': sha, 'commit_time': int(output('git', 'show', '-s', '--format=%ct', 'HEAD')),
            'tree': output('git', 'rev-parse', 'HEAD^{tree}'), 'run': os.environ['GITHUB_RUN_ID'],
            'attempt': os.environ['GITHUB_RUN_ATTEMPT'], 'input_sha256': EXPECTED, **results,
            'parents': PARENTS, 'upstream': UPSTREAM, 'upstream_reference': UPSTREAM_REFERENCE,
            'pubspec_lock_sha256': digest(Path('pubspec.lock').read_bytes()),
            'viewport_sha256': VIEWPORTS, 'visual_counts': VISUAL, 'portrait_viewports': PORTRAIT_VIEWPORTS,
            'png_sha256': {p.name: digest(p.read_bytes()) for p in sorted(COUNTS.parent.glob('*.png'))},
            'version_code': code, 'zipalign_4': True, 'package': meta.splitlines()[0], 'abi': 'arm64-v8a', 'libraries': native, 'signed': False,
            'gradle_overlay': {str(p): digest(p.read_bytes()) for p in [APP, WRAPPER]},
            'apk_sha256': checksum}
    rec = delivery/'receipt.json'
    rec.write_text(json.dumps(data, indent=2) + '\n')
    sums = f"{data['apk_sha256']}  {out.name}\n{digest(rec.read_bytes())}  {rec.name}\n"
    (delivery/'SHA256SUMS').write_text(sums)
    print(sha, data['tree'], data['abi'], sums, sep='\n')
    with open(os.environ['GITHUB_STEP_SUMMARY'], 'a') as summary:
        summary.write(f"Unsigned ARM64 / {sum(PLAN.values())} Flutter + {len(PROBES)} probes passed / `{sha}`\n\n```\n{sums}```\n")


if __name__ == '__main__':
    head = output('git', '-C', CONTROL, 'rev-parse', 'HEAD')
    identity(os.environ, json.loads(Path(os.environ['GITHUB_EVENT_PATH']).read_text()), head)
    check(output('git', '-C', CONTROL, 'show', '-s', '--format=%P', 'HEAD') == PRODUCT,
          'unexpected control parent')
    check(output('git', '-C', CONTROL, 'diff', '--name-only', PRODUCT, 'HEAD').splitlines() ==
          ['.ci/pili5695/checks.py', '.github/workflows/pili-5695.yml'], 'unexpected control changes')
    subprocess.run(['git', '-C', CONTROL, 'diff', '--exit-code', '--quiet', 'HEAD'], check=True)
    print('CI controller:', head, 'product:', PRODUCT)
    print('Full-history versionCode:', version_code())
    if sys.argv[1] in ('inputs', 'tests', 'unsigned'):
        inputs(EXPECTED)
    {'inputs': lambda: None, 'sdk': sdk, 'tests': tests, 'analysis': analysis,
     'unsigned': unsigned, 'receipt': receipt}[sys.argv[1]]()
