#!/bin/bash
# bin/program_enterphone.sh up to the point of dialling: argument checks, the vault, the phone, and keeping the PIN secret.
# (The call itself needs a phone; here adb always refuses it.)
source "$(dirname "$0")/lib.sh"
scratch

mkdir -p "$T/bin"
cp "$repo/bin/program_enterphone.sh" "$T/bin/"
stub auth '[[ -z $AUTHFAIL ]] || exit 1; printf "%s\t%s\n" "${AUTHTEL-6045550100}" "${AUTHPIN-SECRET4711}"'
stub adb 'case $1 in
  start-server) ;;
  devices) printf "List of devices attached\r\n"; [[ -n $NOPHONE ]] || printf "SER123\tdevice\r\n" ;;
  -s) echo "$*" >> "$LOG"; exit 1 ;;   # the phone refuses to start the call
esac'
export LOG="$T/log" PATH="$T/stubs:/usr/bin:/bin"
run() { : > "$LOG"; out="$(bash "$T/bin/program_enterphone.sh" "$@" 2>&1 </dev/null)"; rc=$?; }

echo "arguments"
for args in "" "555" "554 6045551212" "966 6045551212" "abc 6045551212" "565 604555121" "565 0045551212" "565 60455512a2" '565 a[$(touch X)]'; do
  # shellcheck disable=SC2086
  run $args
  assert_nonzero "arguments [$args] are refused" $rc
done
assert_eq "nothing was executed from an argument" "no" "$([[ -e X ]] && echo yes || echo no)"
run 555 6045551212; assert_not_contains "the lowest buzz code is accepted" "Buzz code" "$out"
run 965 6045551212; assert_not_contains "the highest buzz code is accepted" "Buzz code" "$out"

echo "vault"
AUTHFAIL=1 run 565 6045551212
assert_nonzero "a locked vault stops the run" $rc
assert_contains "... with a message" "auth has no phone/lmephone" "$out"
AUTHPIN= run 565 6045551212
assert_nonzero "an empty PIN stops the run" $rc
AUTHPIN="a'b" run 565 6045551212
assert_nonzero "a quote in the PIN is refused" $rc
assert_contains "... and explained" "quote" "$out"

echo "phone"
NOPHONE=1 run 565 6045551212
assert_nonzero "no phone attached stops the run" $rc
assert_contains "... with a message" "no phone attached" "$out"
run 565 6045551212
assert_nonzero "a phone that refuses the call stops the run" $rc
assert_contains "... with a message" "could not start the call" "$out"
assert_contains "adb is told which phone to use" "-s SER123" "$(cat "$LOG")"
assert_not_contains "the PIN is not shown" "SECRET4711" "$out"
assert_contains "the dial string is shown with the PIN masked" "**xxxxxxxx#" "$out"
AUTHPIN='*' run 565 6045551212
assert_not_contains "a PIN of * is not expanded to file names" "$(ls "$T" | head -1)" "$(grep dial <<<"$out")"
finish
