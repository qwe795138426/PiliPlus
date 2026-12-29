"""Optional maintainer tool. Tests consume the checked-in OTFs, not system fonts.

Subset the SC (not the first/JP) face of the local OFL fonts. Use the local
HarfBuzz library; no downloading, font installation or Flutter assets.
"""
import ctypes as ct
import hashlib
from pathlib import Path

P = ct.c_void_p
U = ct.c_uint
hb = ct.CDLL('libharfbuzz.so.0')
sub = ct.CDLL('libharfbuzz-subset.so.0')


def fn(lib, name, result, *args):
    f = getattr(lib, name)
    f.restype, f.argtypes = result, args
    return f


blob_open = fn(hb, 'hb_blob_create_from_file_or_fail', P, ct.c_char_p)
face_new = fn(hb, 'hb_face_create', P, P, U)
input_new = fn(sub, 'hb_subset_input_create_or_fail', P)
unicodes = fn(sub, 'hb_subset_input_unicode_set', P, P)
input_set = fn(sub, 'hb_subset_input_set', P, P, U)
add = fn(hb, 'hb_set_add', None, P, U)
subset = fn(sub, 'hb_subset_or_fail', P, P, P)
get_blob = fn(hb, 'hb_face_reference_blob', P, P)
get_data = fn(hb, 'hb_blob_get_data', P, P, ct.POINTER(U))

# Simplified-Chinese GB2312 + UI punctuation and Western letters/digits.
points = set(range(32, 256)) | set(range(0x2000, 0x2070))
for a in range(0xA1, 0xF8):
    for b in range(0xA1, 0xFF):
        points.update(map(ord, bytes((a, b)).decode('gb2312', 'ignore')))

for style, digest in (
    ('Regular', 'b76b0433203017ca80401b2ee0dd69350349871c4b19d504c34dbdd80541690a'),
    ('Bold', 'faa5f3656a78b2e2d450d27fe8382c778bc2b6bb5ea29c986664a6a435056ceb'),
):
    source = Path('/usr/share/fonts/noto-cjk', f'NotoSansCJK-{style}.ttc')
    assert hashlib.sha256(source.read_bytes()).hexdigest() == digest, source
    face = face_new(blob_open(bytes(source)), 2)
    params = input_new()
    chars = unicodes(params)
    for point in sorted(points):
        add(chars, point)
    # Retain copyright, manufacturer, licence and licence URL name records.
    names = input_set(params, 4)
    for name_id in (0, 8, 13, 14):
        add(names, name_id)
    result = subset(face, params)
    assert result
    size = U()
    address = get_data(get_blob(result), ct.byref(size))
    data = ct.string_at(address, size.value)
    target = Path(__file__).with_name(f'SC-Fixture-{style}.otf')
    target.write_bytes(data)
    print(hashlib.sha256(data).hexdigest(), target.name, len(data))
