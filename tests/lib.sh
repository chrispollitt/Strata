# Tiny helpers shared by the *.test.sh files. Source it, make assertions, end with `finish`.
# Tests only use stand-in commands (stubs) and synthetic data: no network, vault, phone or resident data is touched.

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
pass=0 fail=0

ok()  { pass=$((pass + 1)); printf '  ok   %s\n' "$1"; }
bad() { fail=$((fail + 1)); printf '  FAIL %s\n' "$1"; [[ -z ${2:-} ]] || printf '       %s\n' "$2"; }

assert_eq()           { if [[ $2 == "$3" ]]; then ok "$1"; else bad "$1" "expected [$2], got [$3]"; fi; }
assert_contains()     { if [[ $3 == *"$2"* ]]; then ok "$1"; else bad "$1" "[$3] does not contain [$2]"; fi; }
assert_not_contains() { if [[ $3 != *"$2"* ]]; then ok "$1"; else bad "$1" "[$3] contains [$2]"; fi; }
assert_status()       { if [[ $2 -eq $3 ]]; then ok "$1"; else bad "$1" "expected exit $2, got $3"; fi; }
assert_nonzero()      { if [[ $2 -ne 0 ]]; then ok "$1"; else bad "$1" "expected a non-zero exit"; fi; }

# A scratch directory that is removed when the test ends.
scratch() { T="$(mktemp -d)" || exit 1; trap 'rm -rf "$T"' EXIT; }

# stub NAME BODY: a command in $T/stubs that runs BODY (put $T/stubs first on PATH to use it).
stub() { mkdir -p "$T/stubs"; printf '#!/bin/bash\n%s\n' "$2" > "$T/stubs/$1"; chmod +x "$T/stubs/$1"; }

finish() { printf '%s passed, %s failed\n' "$pass" "$fail"; (( fail == 0 )); }
