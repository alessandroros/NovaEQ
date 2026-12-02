#!/bin/zsh
# Extracts every localizable string from the Swift sources and checks that each
# Resources/<lang>.lproj/Localizable.strings translates all of them.
# Strings built at runtime (preset names) are listed in EXTRA below.
set -euo pipefail
cd "${0:A:h}/.."

OUT=$(mktemp -d)
swift build --product NovaEQ -Xswiftc -emit-localized-strings -Xswiftc -emit-localized-strings-path -Xswiftc "$OUT" >/dev/null

python3 -I - "$OUT" Resources <<'PY'
import json, os, subprocess, sys
out, res = sys.argv[1], sys.argv[2]
EXTRA = {"Flat", "Bass Boost", "Focus", "Smiley", "Music (V)", "Voice / Podcast", "FPS (footsteps)"}
IGNORE = {"", "%lld%%", "–"}
keys = set(EXTRA)
for f in os.listdir(out):
    for table in json.load(open(os.path.join(out, f))).get("tables", {}).values():
        keys |= {e["key"] for e in table}
keys -= IGNORE
ok = True
for lang in sorted(d for d in os.listdir(res) if d.endswith(".lproj")):
    strings = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", os.path.join(res, lang, "Localizable.strings")]))
    missing = sorted(keys - strings.keys())
    unused = sorted(strings.keys() - keys)
    print(f"{lang:8} {len(strings)} strings, {len(missing)} missing, {len(unused)} unused")
    for k in missing: print(f"   missing: {k!r}")
    for k in unused: print(f"   unused:  {k!r}")
    ok &= not missing
sys.exit(0 if ok else 1)
PY
