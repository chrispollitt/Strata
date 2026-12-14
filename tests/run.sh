#!/bin/bash
# Run every test: the shell tests (stand-in commands, no network) and the node tests (synthetic workbooks).
#   tests/run.sh            all of them
#   tests/run.sh add_fob    only the shell tests whose name contains "add_fob" (the node tests are skipped)
# The node tests need `npm install` in enterphone-display; without it they are skipped with a note.
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

filter=${1:-}
failed=()

for t in tests/*.test.sh; do
  [[ -z $filter || $t == *"$filter"* ]] || continue
  echo "== $t"
  bash "$t" || failed+=("$t")
done

if [[ -z $filter ]]; then
  echo "== tests/node"
  if [[ ! -d enterphone-display/node_modules ]]; then
    echo "  skip: run 'npm install' in enterphone-display first"
  elif ! command -v node >/dev/null; then
    echo "  skip: node is not installed"
  else
    out="$(node --test tests/node/*.test.mjs 2>&1)"; rc=$?
    grep -a -E '^(not ok|# (tests|pass|fail))' <<<"$out"
    ((rc == 0)) || { grep -a -E '^\s+(error:|message:)' <<<"$out" | head -20; failed+=("tests/node"); }
  fi
fi

echo
if ((${#failed[@]})); then echo "FAILED: ${failed[*]}"; exit 1; fi
echo "all tests passed"
