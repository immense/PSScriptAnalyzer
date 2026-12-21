#!/usr/bin/env bash
set -eu
python3 - "$@" <<'PY'
import hashlib, sys, zipfile

def hashes(path):
    with zipfile.ZipFile(path) as package:
        return {name: hashlib.sha256(package.read(name)).hexdigest()
                for name in package.namelist()}

old, new = map(hashes, sys.argv[1:])
print(f'{len(old)} old entries, {len(new)} new entries')
for name in sorted(old.keys() | new.keys()):
    if old.get(name) != new.get(name):
        print(name, old.get(name, 'absent'), '->', new.get(name, 'absent'))
PY
