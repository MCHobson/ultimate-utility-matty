"""Rename attachments exported by `xcresulttool export attachments` to their
human names (e.g. goals-dark.png) using the manifest.json it writes."""
import json
import os
import sys

folder = sys.argv[1]
manifest_path = os.path.join(folder, "manifest.json")
if not os.path.exists(manifest_path):
    sys.exit(0)

with open(manifest_path) as f:
    manifest = json.load(f)

for test in manifest:
    for attachment in test.get("attachments", []):
        exported = attachment.get("exportedFileName")
        suggested = attachment.get("suggestedHumanReadableName") or exported
        if not exported:
            continue
        # Suggested names look like "goals-dark_0_<uuid>.png"; keep the first part.
        name = suggested.split("_")[0]
        extension = os.path.splitext(exported)[1]
        source = os.path.join(folder, exported)
        target = os.path.join(folder, name + extension)
        if os.path.exists(source) and not os.path.exists(target):
            os.rename(source, target)
