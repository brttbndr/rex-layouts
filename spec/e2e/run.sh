#!/usr/bin/env bash
# End-to-end test against your Rex server. It makes a scratch session with
# four panes, runs spec/e2e/driver.lua in it, prints PASS or FAIL per case,
# and removes the session. It touches no other session.
set -euo pipefail

repo="$(cd "$(dirname "$0")/../.." && pwd)"
label="rex-layouts-e2e"
lib="$(mktemp -d)"

cleanup() {
    rex kill "$label" >/dev/null 2>&1 || true
    rm -rf "$lib"
}
trap cleanup EXIT

command -v rex >/dev/null || { echo "rex is not on PATH" >&2; exit 2; }
ln -s "$repo" "$lib/rex-layouts"
rex kill "$label" >/dev/null 2>&1 || true

rex new "$label" --shell=none -- sleep 600 >/dev/null
for direction in below right below; do
    rex split -s "$label" --split="$direction" --shell=none -- sleep 600 >/dev/null
done

result="$(rex do -s "$label" "$repo/spec/e2e/driver.lua" lib="$lib" --json)"

python3 -I -c '
import json, sys
cases = json.loads(sys.argv[1])
failed = 0
for c in cases:
    print(("PASS" if c["ok"] else "FAIL"), c["name"], "-", c["detail"])
    failed += not c["ok"]
print(f"{len(cases) - failed} passed, {failed} failed")
sys.exit(1 if failed else 0)
' "$result"
