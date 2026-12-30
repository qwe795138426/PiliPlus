"""Reproduce the project's Android patch lists on a fresh, job-local SDK and Pub cache."""
import hashlib
import os
from pathlib import Path
import re
import subprocess

ROOT = Path.cwd()
SCRIPTS = ROOT / 'lib/scripts'
PACKAGES = ('material_ui-1.14.0', 'cupertino_ui-1.1.8')


def check(ok, message):
    if not ok:
        raise SystemExit(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def patch_lists():
    raw = (SCRIPTS / 'patch.ps1').read_bytes()
    check(digest(raw) == 'ac168cbbe8eca00bc654bc18a55a62edeb0695d2aa0081c4d44005aa0d78b5f8', 'unexpected patch script')
    script = raw.decode()
    paths = dict(re.findall(r'^\$(\w+) = "(lib/scripts/[\w/]+\.patch)"', script, re.M))
    groups = []
    for var, additions, count in [('patches', ['BottomSheetAndroidPatch', 'ScrollViewPatch', 'NavigatorPatch'], 28),
                                  ('patches_material', ['BottomSheetAndroidPatchMaterial'], 11),
                                  ('patches_cupertino', [], 1)]:
        body = re.search(r'\$' + var + r'\s*=\s*@\(([^)]*)\)', script)[1]
        files = [ROOT / paths[k] for k in re.findall(r'\$(\w+)', body) + additions]
        check(len(set(files)) == len(files) == count, var)
        groups.append(files)
    return groups


def affected(files):
    return sorted({line[6:] for f in files for line in f.read_text().splitlines() if line.startswith('+++ b/')})


def snapshot(folder, files):
    return digest(''.join(f'{digest((folder / p).read_bytes())}  {p}\n' for p in affected(files)).encode())


def patch(folder, files):
    for path in files:
        subprocess.run(['git', 'apply', '--whitespace=nowarn', str(path)], cwd=folder, check=True)


def install():
    tmp = Path(os.environ['RUNNER_TEMP']).resolve()
    sdk = Path(os.environ['FLUTTER_ROOT']).resolve()
    cache = Path(os.environ['PUB_CACHE']).resolve()
    check(os.environ.get('GITHUB_ACTIONS') == 'true' and sdk == tmp/'flutter' and cache == tmp/'pili-pub', 'CI only')
    check(not any((cache/'hosted/pub.dev'/p).exists() for p in PACKAGES), 'expected fresh package inputs')
    groups = patch_lists()
    patch(sdk, groups[0])
    subprocess.run(['flutter', '--no-version-check', 'pub', 'get', '--enforce-lockfile'], check=True)
    folders = [sdk] + [cache/'hosted/pub.dev'/p for p in PACKAGES]
    for folder, files in zip(folders[1:], groups[1:]):
        patch(folder, files)
    for folder, files, expected in zip(folders, groups, EXPECTED, strict=True):
        actual = snapshot(folder, files)
        print(folder.name, len(files), 'post-patch digest', actual)
        check(actual == expected, 'patched framework or package differs from reference')


EXPECTED = (
    '43d022ef8402a5449b316e3fa30933940ce8f6180b0ec77df8ddd2c6e2499bb3',
    'db802bb2f3696dc89c691a7aa3c894a10d4f09233a7806669757c6083f8b6e37',
    '63db196f77468df2641739ce0d2874aec5453906742da9746d0f52a75eee5277',
)
if __name__ == '__main__':
    install()
