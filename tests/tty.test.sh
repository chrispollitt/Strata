#!/bin/bash
# The table output on a real terminal (a pseudo-terminal): the width comes from the terminal or COLUMNS, long values wrap,
# a too-narrow terminal gets an error, the table goes through the pager. Needs python3 with the pty module (Cygwin, Linux).
source "$(dirname "$0")/lib.sh"
scratch
command -v perl >/dev/null || { echo "  skip (no perl)"; exit 0; }
py=""
for c in python3 python; do
  if command -v "$c" >/dev/null && "$c" -c 'import pty, fcntl, termios, os; os.waitstatus_to_exitcode' 2>/dev/null; then py=$c; break; fi
done
[[ -n $py ]] || { echo "  skip (needs python3 with the pty module: Cygwin or Linux)"; exit 0; }

out="$(timeout 120 "$py" "$repo/tests/tty_table.py" "$repo/bin/lib" "$T/paged.txt" 2>&1)"
while IFS= read -r line; do
  case $line in
    PASS*) ok "${line#PASS }" ;;
    FAIL*) bad "${line#FAIL }" ;;
  esac
done <<<"$out"
[[ $pass -gt 0 || $fail -gt 0 ]] || bad "the terminal test produced no result" "$out"
finish
