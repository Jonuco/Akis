#!/usr/bin/env python3
"""Build a tiny synthetic DNG (no camera, no third-party photo): 32x24 RGGB 12-bit CFA,
EXIF orientation 6, and sample.jpg (16x12) embedded as a SubIFD JPEG preview.
bare.dng is the same CFA without the preview, so previews use LibRaw's half-size decode."""
import pathlib
import struct

root = pathlib.Path(__file__).resolve().parents[1] / 'Tests/ViewerCoreTests/Fixtures'
preview = (root / 'sample.jpg').read_bytes()
W, H = 32, 24
# Left half red, right half blue, on a mid-grey green channel.
cfa = bytearray()
for y in range(H):
    for x in range(W):
        red, blue = x < W // 2, x >= W // 2
        if y % 2 == 0 and x % 2 == 0: v = 3600 if red else 200
        elif y % 2 == 1 and x % 2 == 1: v = 3600 if blue else 200
        else: v = 1000
        cfa += struct.pack('<H', v)

SHORT, LONG, BYTE, ASCII, RATIONAL, SRATIONAL = 3, 4, 1, 2, 5, 10
SIZES = {BYTE: 1, ASCII: 1, SHORT: 2, LONG: 4, RATIONAL: 8, SRATIONAL: 8}
FMT = {BYTE: 'B', ASCII: 'B', SHORT: 'H', LONG: 'I', RATIONAL: 'I', SRATIONAL: 'i'}

def ifd(entries, offset, extra_start):
    """entries: (tag, type, values); returns (ifd bytes, extra bytes) laid out at offset."""
    entries = sorted(entries)
    body, extra = b'', b''
    for tag, typ, values in entries:
        if typ == ASCII: values = list(values.encode() + b'\0')
        count = len(values) // 2 if typ in (RATIONAL, SRATIONAL) else len(values)
        data = struct.pack('<%d%s' % (len(values), FMT[typ]), *values)
        if len(data) <= 4:
            body += struct.pack('<HHI', tag, typ, count) + data.ljust(4, b'\0')
        else:
            body += struct.pack('<HHII', tag, typ, count, extra_start + len(extra))
            extra += data + (b'\0' if len(data) % 2 else b'')
    return struct.pack('<H', len(entries)) + body + struct.pack('<I', 0), extra

IFD0, SUB = 8, 1024
raw_at, jpg_at = 2048, 2048 + len(cfa)
sub_entries = [(254, LONG, [1]), (256, LONG, [16]), (257, LONG, [12]), (258, SHORT, [8, 8, 8]),
               (259, SHORT, [7]), (262, SHORT, [6]), (273, LONG, [jpg_at]), (277, SHORT, [3]),
               (278, LONG, [12]), (279, LONG, [len(preview)])]
main_entries = [(254, LONG, [0]), (256, LONG, [W]), (257, LONG, [H]), (258, SHORT, [16]),
                (259, SHORT, [1]), (262, SHORT, [32803]), (271, ASCII, 'Akis'), (272, ASCII, 'Synthetic'),
                (273, LONG, [raw_at]), (274, SHORT, [6]), (277, SHORT, [1]), (278, LONG, [H]),
                (279, LONG, [len(cfa)]), (284, SHORT, [1]), (330, LONG, [SUB]),
                (33421, SHORT, [2, 2]), (33422, BYTE, [0, 1, 1, 2]), (50706, BYTE, [1, 4, 0, 0]),
                (50708, ASCII, 'Akis Synthetic'), (50714, LONG, [0]), (50717, LONG, [4095]),
                (50721, SRATIONAL, [1, 1, 0, 1, 0, 1, 0, 1, 1, 1, 0, 1, 0, 1, 0, 1, 1, 1]),
                (50728, RATIONAL, [1, 1, 1, 1, 1, 1]), (50778, SHORT, [21])]
main_ifd, main_extra = ifd(main_entries, IFD0, IFD0 + 2 + 12 * len(main_entries) + 4)
sub_ifd, sub_extra = ifd(sub_entries, SUB, SUB + 2 + 12 * len(sub_entries) + 4)
out = bytearray(b'II*\0' + struct.pack('<I', IFD0))
out += main_ifd + main_extra
assert len(out) <= SUB
out = out.ljust(SUB, b'\0') + sub_ifd + sub_extra
assert len(out) <= raw_at
out = out.ljust(raw_at, b'\0') + cfa + preview
(root / 'sample.dng').write_bytes(bytes(out))

bare_entries = [e for e in main_entries if e[0] != 330]
bare_ifd, bare_extra = ifd(bare_entries, IFD0, IFD0 + 2 + 12 * len(bare_entries) + 4)
bare = (b'II*\0' + struct.pack('<I', IFD0) + bare_ifd + bare_extra).ljust(raw_at, b'\0') + cfa
(root / 'bare.dng').write_bytes(bare)
