#!/bin/bash
# bin/add_fob.sh: argument checks and the hand-off to the Playwright test, with stand-in auth and npx.
source "$(dirname "$0")/lib.sh"
scratch

mkdir -p "$T/bin" "$T/webautomation/node_modules"
cp "$repo/bin/add_fob.sh" "$T/bin/"
stub auth '[[ -z $AUTHFAIL ]] || exit 1; printf "%s\t%s\n" "${AUTHUSER-fobuser}" "${AUTHPASS-pass word}"'
stub npx '{ echo "args=$*"; echo "user=$MESH_USER pass=$MESH_PASS unit=$UNITNUM fob=$FOBNUM"; } >> "$LOG"'
export LOG="$T/log" PATH="$T/stubs:/usr/bin:/bin"
run() { : > "$LOG"; out="$(bash "$T/bin/add_fob.sh" "$@" 2>&1)"; rc=$?; }

run 101 12345
assert_status "a valid suite and fob run" 0 $rc
assert_contains "the test is started" "args=playwright test addfob" "$(cat "$LOG")"
assert_contains "unit and fob go to the test in the environment" "unit=101 fob=12345" "$(cat "$LOG")"
assert_contains "the vault login goes to the test, a password with a space intact" "user=fobuser pass=pass word" "$(cat "$LOG")"
assert_not_contains "the password is never printed" "pass word" "$out"
run 314 1 debug
assert_contains "the debug flag is passed on" "--debug" "$(cat "$LOG")"
run Garbage 777
assert_status "a name instead of a suite is allowed" 0 $rc

for u in 745 100 315 400 500 999; do
  run "$u" 12345
  assert_nonzero "unit $u (a buzz code or no suite) is refused" $rc
  assert_eq "unit $u: nothing was run" "" "$(cat "$LOG")"
done
for u in 101 109 110 114 201 214 301 314; do
  run "$u" 1
  assert_status "suite $u is accepted" 0 $rc
done
run 101 12a
assert_nonzero "a fob with letters is refused" $rc
run 101
assert_nonzero "a missing fob is refused" $rc
run
assert_nonzero "no arguments is refused" $rc

AUTHFAIL=1 run 101 12345
assert_nonzero "a failing vault stops the run" $rc
assert_contains "... with a message" "cannot get the MESH login" "$out"
assert_eq "... before anything is started" "" "$(cat "$LOG")"
AUTHPASS= run 101 12345
assert_nonzero "an empty password stops the run" $rc
rm -rf "$T/webautomation/node_modules"
run 101 12345
assert_contains "a missing npm install is explained" "npm install" "$out"
finish
