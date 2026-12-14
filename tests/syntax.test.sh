#!/bin/bash
# Every shell script parses; every Perl script compiles (skipped where the Perl modules are not installed);
# the repo holds no resident data and no retired paths.
source "$(dirname "$0")/lib.sh"
cd "$repo" || exit 1

echo "shell syntax"
for f in setup.sh bin/*.sh enterphone-display/*.sh tests/*.sh; do
  if bash -n "$f" 2>/dev/null; then ok "$f"; else bad "$f" "$(bash -n "$f" 2>&1 | head -1)"; fi
done

echo "perl syntax"
if command -v perl >/dev/null; then
  for f in bin/*.pl; do
    out="$(perl -c "$f" 2>&1)"
    if [[ $out == *"syntax OK"* ]]; then ok "$f"
    elif [[ $out == *"Can't locate"* ]]; then printf '  skip %s (%s)\n' "$f" "$(sed -n "s/^Can't locate \([^ ]*\).*/needs \1/p" <<<"$out" | head -1)"
    else bad "$f" "$(head -1 <<<"$out")"; fi
  done
else
  echo "  skip (no perl)"
fi

echo "repo hygiene"
tracked="$(git ls-files)"
assert_eq "no spreadsheets or CSVs are tracked" "" "$(grep -E '\.(xlsx|csv)$' <<<"$tracked")"
assert_eq "no generated directory images are tracked" "" "$(grep -E '(^|/)directory\.(png|svg)$' <<<"$tracked")"
# the [x] trick keeps these patterns from matching this very file
assert_eq "no references to the old file-sync folder" "" "$(git grep -il '[D]ropbox' -- . ':!tests' | tr '\n' ' ')"
assert_eq "no calls to the retired /root/bin scripts" "" "$(git grep -l '/[r]oot/bin' -- . ':!tests' | tr '\n' ' ')"
finish
