#!/usr/bin/env bash
#
# Export the macOS `defaults` domains listed in domains.txt into this folder,
# one <bundle-id>.plist per domain, as diff-friendly XML with transient noise
# (Sparkle auto-updater state, window-frame autosave) stripped out.
#
# Usage: ./export.sh

set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

while IFS= read -r domain; do
  [[ -z "$domain" || "$domain" == \#* ]] && continue

  out="$DIR/$domain.plist"
  if ! defaults export "$domain" "$out" 2>/dev/null; then
    echo "skip:     $domain (no such domain on this machine)"
    continue
  fi

  # Strip transient keys and re-emit as XML. plistlib handles arbitrary key
  # names (dots, spaces) that trip up PlistBuddy/plutil keypaths.
  python3 - "$out" <<'PY'
import json, plistlib, sys

path = sys.argv[1]
NOISE = {
    "SUEnableAutomaticChecks", "SUHasLaunchedBefore", "SULastCheckTime",
    "SUUpdateGroupIdentifier", "SUSkippedVersion", "SUSendProfileInfo",
    "SUAutomaticallyUpdate",
    # Rectangle, Hyperkey: last version launched, bumps on every update.
    "lastVersion",
    # Thaw: runtime state tied to this machine's displays and running apps.
    "KnownDisplays", "LastSettingsPane", "LastWhatsNewVersion",
    "MenuBarConcealSnapshots", "MenuBarFailureLedgerVersion",
    "MenuBarItemManager.positionStoreHygieneCandidates",
}
NOISE_PREFIXES = (
    "NSWindow Frame ", "NSSplitView ", "NSNavPanel", "NSOSPLastRootDirectory",
    "MenuBarItemManager.learned",
)
with open(path, "rb") as f:
    data = plistlib.load(f)
for key in list(data):
    # Bookmarks are sandbox file references that only resolve on this machine.
    if key in NOISE or key.startswith(NOISE_PREFIXES) or key.endswith("Bookmark"):
        del data[key]
    elif isinstance(data[key], bytes):
        # Thaw stores settings as JSON blobs with random key order; sort them
        # so the diff shows real changes instead of re-encoded base64.
        try:
            blob = json.loads(data[key])
        except ValueError:
            continue
        data[key] = json.dumps(blob, sort_keys=True, separators=(",", ":")).encode()
with open(path, "wb") as f:
    plistlib.dump(data, f, fmt=plistlib.FMT_XML)
PY

  echo "exported: $domain"
done < "$DIR/domains.txt"
