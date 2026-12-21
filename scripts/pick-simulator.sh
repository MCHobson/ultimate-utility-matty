#!/usr/bin/env bash
# Print the UDID of an available iPhone simulator on the newest installed iOS.
set -euo pipefail
xcrun simctl list devices available -j | python3 -c '
import json, re, sys
devices = json.load(sys.stdin)["devices"]
def version(runtime):
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    return tuple(map(int, m.groups())) if m else None
candidates = [
    (version(rt), d["name"], d["udid"])
    for rt, ds in devices.items() if version(rt)
    for d in ds if d["name"].startswith("iPhone")
]
if not candidates:
    sys.exit("No iPhone simulator available")
# Newest iOS first; prefer plain "iPhone NN" models over Pro/Plus/SE.
candidates.sort(key=lambda c: (c[0], bool(re.fullmatch(r"iPhone \d+", c[1]))), reverse=True)
print(candidates[0][2])
print(f"Using {candidates[0][1]} (iOS {candidates[0][0][0]}.{candidates[0][0][1]})", file=sys.stderr)
'
