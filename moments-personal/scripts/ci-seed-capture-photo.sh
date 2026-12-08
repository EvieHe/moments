#!/usr/bin/env bash
set -euo pipefail
# Only the real picker success test needs a Photos-library fixture. Never
# write to a developer's physical device or add media to unrelated CI lanes.
if ! grep -q '/testGlobalCapturePickerSelectionUsesExistingTodayJournal$' "$1"; then
  exit 0
fi
fixture="$RUNNER_TEMP/moments-global-capture-fixture.png"
python3 - "$fixture" <<'PY'
import struct, sys, zlib
from pathlib import Path
w,h=144,112
def chunk(kind, data):
    return struct.pack(">I",len(data))+kind+data+struct.pack(">I",zlib.crc32(kind+data)&0xffffffff)
rows=[]
for y in range(h):
    row=bytearray([0])
    for x in range(w):
        color=(188,152,113) if ((x-72)/38)**2+((y-57)/30)**2<1 else (112+x//5,140+y//7,124)
        row.extend(color)
    rows.append(row)
Path(sys.argv[1]).write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack(">IIBBBBB",w,h,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(rows)))+chunk(b'IEND',b''))
PY
xcrun simctl addmedia "$MOMENTS_CI_UDID" "$fixture"
