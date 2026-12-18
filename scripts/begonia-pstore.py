#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0
"""Compare OrangeFox console records with a pre-boot snapshot and kernel ZIP."""
import argparse
import hashlib
from pathlib import Path
import re
import sys
import zipfile
import zlib


def banner(archive):
    with zipfile.ZipFile(archive) as package:
        payload = package.read("Image.gz-dtb")
    # Stop at the end of the first gzip stream, before the appended DTB.
    image = zlib.decompress(payload, 16 + zlib.MAX_WBITS)
    match = re.search(rb"Linux version [^\0\n]+ #[0-9]+[^\0\n]*\n", image)
    if not match:
        raise ValueError("No kernel build banner in Image.gz-dtb")
    return match.group().rstrip()


def records(directory):
    if not directory.is_dir():
        raise ValueError(f"Missing pstore directory {directory}")
    for path in sorted(directory.glob("console-ramoops*")):
        data = path.read_bytes()
        yield path.name, hashlib.sha256(data).hexdigest(), data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("zip", type=Path)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path, nargs="?")
    args = parser.parse_args()
    expected = banner(args.zip)
    print("Expected", expected.decode(errors="replace"))
    seen = {digest for _, digest, _ in records(args.before)}
    if args.after is None:
        return 0
    found = False
    for name, digest, data in records(args.after):
        banners = re.findall(rb"Linux version [^\0\r\n]+", data)
        if digest in seen:
            state = "unchanged"
        elif banners == [expected]:
            state = "changed, matching build"
            found = True
        elif banners:
            state = "different or ambiguous build"
        else:
            state = "no build banner"
        print(name, digest, state)
    if not found:
        print("No changed console record attributable to this build.")
        return 3
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, KeyError, ValueError, zipfile.BadZipFile, zlib.error) as exc:
        sys.exit(str(exc))
