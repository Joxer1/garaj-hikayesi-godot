#!/usr/bin/env python3
"""Build a portable Windows update from two unmodified release EXEs.

Usage: python tools/update/make_windows_delta.py OLD.exe NEW.exe OLD_VERSION OUTPUT_DIR
The printed metadata belongs under windows-update.json's "deltas" array.
Same bytes are copied from the installed EXE; only unmatched bytes go in the patch.
"""
import argparse
import hashlib
import json
import re
import struct
from collections import defaultdict
from pathlib import Path

BLOCK = 16_384
ALIGN = 16
LIMIT = 192 * 1024 * 1024


def encode(old, new):
    # Game package entries and PE data are aligned to 16 bytes. Index the old
    # binary at larger intervals, then look for matches even after offsets shift.
    index = defaultdict(list)
    for pos in range(0, len(old) - BLOCK + 1, BLOCK):
        key = old[pos:pos + ALIGN]
        # The exact 16 KiB block is verified below; cap repeats of common anchors.
        if len(index[key]) < 16:
            index[key].append(pos)
    patch = bytearray(b"GHDP" + struct.pack("<II", len(old), len(new)))
    pos = start = 0
    while pos + BLOCK <= len(new):
        matched = -1
        candidates = index.get(new[pos:pos + ALIGN], ())
        if candidates:
            block = new[pos:pos + BLOCK]
            for offset in candidates:
                if old[offset:offset + BLOCK] == block:
                    matched = offset
                    break
        if matched < 0:
            pos += ALIGN
            continue
        # Grow exact matching ranges backward and forward. This recovers the
        # tail of the previous block and avoids encoding unchanged bytes.
        lo = pos
        back = matched
        while lo - ALIGN >= start and back >= ALIGN and new[lo-ALIGN:lo] == old[back-ALIGN:back]:
            lo -= ALIGN
            back -= ALIGN
        hi = pos + BLOCK
        head = matched + BLOCK
        while hi + BLOCK <= len(new) and head + BLOCK <= len(old) and new[hi:hi + BLOCK] == old[head:head + BLOCK]:
            hi += BLOCK
            head += BLOCK
        while hi + ALIGN <= len(new) and head + ALIGN <= len(old) and new[hi:hi + ALIGN] == old[head:head + ALIGN]:
            hi += ALIGN
            head += ALIGN
        if lo > start:
            patch += struct.pack("<BI", 1, lo - start) + new[start:lo]
        patch += struct.pack("<BII", 0, hi - lo, back)
        start = pos = hi
    if start < len(new):
        patch += struct.pack("<BI", 1, len(new) - start) + new[start:]
    return bytes(patch)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("old", "new", "from_version", "directory"):
        parser.add_argument(arg)
    args = parser.parse_args()
    if not re.fullmatch(r"(0|[1-9][0-9]{0,4})(\.(0|[1-9][0-9]{0,4})){2}", args.from_version):
        parser.error("from_version is not a version number")
    old, new = (Path(f).read_bytes() for f in (args.old, args.new))
    if any(not (64 <= len(d) <= LIMIT and d.startswith(b"MZ")) for d in (old, new)):
        parser.error("both files must be supported Windows EXEs")
    patch = encode(old, new)
    if len(patch) >= len(new) * .75:
        print("Patch exceeds the 75% limit; ship the full EXE only.")
        return
    name = f"Garaj-Hikayesi-Windows-from-{args.from_version}.gupd"
    dest = Path(args.directory)
    dest.mkdir(parents=True, exist_ok=True)
    (dest / name).write_bytes(patch)
    print(json.dumps(dict(from_version=args.from_version, base_sha256=hashlib.sha256(old).hexdigest(),
                          base_size=len(old), sha256=hashlib.sha256(patch).hexdigest(), size=len(patch), file=name)))


if __name__ == "__main__":
    main()
