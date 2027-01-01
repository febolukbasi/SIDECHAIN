#!/bin/sh
# Runs every test at once. One line each on success. Pass -v for all measurements.
cd "$(dirname "$0")/.." || exit 1
GODOT=${GODOT:-godot}
logs=$(mktemp -d)
"$GODOT" --headless --import >/dev/null 2>&1
for t in tests/*_test.tscn; do
	timeout 300 "$GODOT" --headless --fixed-fps 120 "res://$t" -- "$@" >"$logs/$(basename "$t")" 2>&1 &
done
wait
fail=0
for log in "$logs"/*; do
	if grep -q ': OK$' "$log" && ! grep -q 'SCRIPT ERROR' "$log"; then
		[ "$1" = "-v" ] && grep '(' "$log"
		grep ': OK$' "$log"
	else
		cat "$log"
		fail=1
	fi
done
rm -r "$logs"
exit $fail
