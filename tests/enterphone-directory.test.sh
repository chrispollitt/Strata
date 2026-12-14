#!/bin/bash
# bin/enterphone-directory.sh with stand-in node, publish.sh and file openers: modes, options, the confirm-before-send step.
source "$(dirname "$0")/lib.sh"
scratch

# a copy of the script in a fake repo, so that its ../enterphone-display is ours
mkdir -p "$T/bin" "$T/enterphone-display/node_modules"
cp "$repo/bin/enterphone-directory.sh" "$T/bin/"
printf '#!/bin/bash\necho "PUBLISH $*" >> "$LOG"\n' > "$T/enterphone-display/publish.sh"; chmod +x "$T/enterphone-display/publish.sh"
stub node 'echo "node $*" >> "$LOG"
case $1 in
  *inset.mjs) out=out.pdf; for ((i=1;i<=$#;i++)); do [[ ${!i} == --out ]] && { j=$((i+1)); out=${!j}; }; done
              echo "warning: a warning"; echo "42 entries, 21 rows -> $out" ;;
  *)          echo "42 entries, 3 columns of 14 -> directory.png"; touch directory.png ;;
esac
exit ${NODERC:-0}'
for opener in cygstart xdg-open open; do stub "$opener" 'echo "OPEN $*" >> "$LOG"'; done

export LOG="$T/log" PATH="$T/stubs:/usr/bin:/bin"
run() { : > "$LOG"; out="$(bash "$T/bin/enterphone-directory.sh" "$@" 2>&1 </dev/null)"; rc=$?; }
log() { cat "$LOG"; }

echo "print"
run print --out "$T/a.pdf"
assert_status "print exits 0" 0 $rc
assert_contains "print passes --out to inset.mjs" "inset.mjs --out" "$(log)"
assert_contains "print opens the PDF" "OPEN" "$(log)"
assert_contains "print shows what node said" "42 entries, 21 rows" "$out"
run print --no-open --out "$T/a.pdf"
assert_not_contains "--no-open does not open anything" "OPEN" "$(log)"
assert_not_contains "--no-open is not passed on to node" "no-open" "$(log)"
run print --xlsx "$T/in.xlsx" --out "$T/a.pdf"
assert_contains "print passes --xlsx on" "--xlsx" "$(log)"
NODERC=1 run print --out "$T/a.pdf"
assert_nonzero "print fails when node fails" $rc
assert_not_contains "print opens nothing when node fails" "OPEN" "$(log)"
run print --out
assert_status "--out without a value is a usage error" 2 $rc

echo "panel"
run panel --build-only
assert_status "build-only exits 0" 0 $rc
assert_not_contains "build-only does not publish" "PUBLISH" "$(log)"
assert_not_contains "build-only does not open" "OPEN" "$(log)"
run panel pi@host
assert_nonzero "panel without a terminal and without --yes refuses to send" $rc
assert_contains "... and says why" "no terminal" "$out"
assert_not_contains "... and sends nothing" "PUBLISH" "$(log)"
run panel --yes pi@host
assert_status "--yes sends" 0 $rc
assert_contains "--yes copies the image that was built (no rebuild in publish.sh)" "PUBLISH --no-build pi@host" "$(log)"
assert_not_contains "--yes does not stop to look at the image" "OPEN" "$(log)"
ENTERPHONE_DISPLAY_HOST=pi@fromenv run panel --yes
assert_contains "the host comes from ENTERPHONE_DISPLAY_HOST" "pi@fromenv" "$(log)"
run panel --yes
assert_contains "... else it is pi@enterphone" "pi@enterphone" "$(log)"

echo "panel: the confirm step"
for answer in y Y yes; do
  echo "$answer" > "$T/ans"
  ENTERPHONE_TTY="$T/ans" run panel pi@host
  assert_contains "answer '$answer' sends" "PUBLISH --no-build pi@host" "$(log)"
  assert_contains "answer '$answer': the image was opened first" "OPEN" "$(log)"
done
for answer in n N "" maybe; do
  echo "$answer" > "$T/ans"
  ENTERPHONE_TTY="$T/ans" run panel pi@host
  assert_not_contains "answer '$answer' does not send" "PUBLISH" "$(log)"
  assert_nonzero "answer '$answer' exits non-zero" $rc
done

echo "usage"
run
assert_status "no arguments: usage" 2 $rc
run frobnicate
assert_status "unknown mode: usage" 2 $rc
run panel --yes a b
assert_status "too many arguments: usage" 2 $rc
run --help
assert_status "--help exits 0" 0 $rc
assert_contains "--help shows the usage text" "enterphone-directory.sh print" "$out"
rm -rf "$T/enterphone-display/node_modules"
run print
assert_contains "a missing npm install is explained" "npm install" "$out"
finish
