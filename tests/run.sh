#!/bin/sh
# Runs every test. One line each on success. Pass -v for all measurements.
cd "$(dirname "$0")/.." || exit 1
GODOT=${GODOT:-godot}
"$GODOT" --headless --import >/dev/null 2>&1
fail=0
for t in tests/*_test.tscn; do
	timeout 300 "$GODOT" --headless --fixed-fps 120 "res://$t" -- "$@" 2>&1 | grep -v '^Godot Engine\|^$' | tee /tmp/sidechain_test.log
	grep -q ': OK$' /tmp/sidechain_test.log && ! grep -q 'SCRIPT ERROR\|FAILED' /tmp/sidechain_test.log || fail=1
done
exit $fail
