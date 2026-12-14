#!/bin/bash
# Add a fob to a unit in the MESH admin site (the Playwright "addfob" test in the WebAutomation repo).
# Usage: add_fob.sh UNIT FOB [debug]     UNIT is the suite (101-114, 201-214, 301-314) or a name such as Garbage, NOT the buzz code

function main {
  local unit="${1?1st arg must be Unit (not BuzzCode!)}"
  local fob="${2?2nd arg must be FobNumber}"
  local debug="${3+--debug}"
  local dir="${WEBAUTOMATION_DIR:-$HOME/github/chrispollitt/WebAutomation}"

  # a number must be a real suite: that catches a buzz code (555-965) typed by mistake
  if [[ $unit =~ ^[0-9]+$ ]] && [[ ! $unit =~ ^[1-3]0[1-9]$ && ! $unit =~ ^[1-3]1[0-4]$ ]]; then
    echo "Unit '$unit' is not a suite (101-114, 201-214, 301-314): is it a buzz code?"
    return 1
  fi
  if [[ ! $fob =~ ^[0-9]+$ ]]; then
    echo "Fob '$fob' must be the fob number (digits only)"
    return 1
  fi

  cd "$dir" || { echo "no such directory: $dir"; return 1; }
  NODE_PATH="$(cygpath -w "$HOME/user_js")"
  export NODE_PATH
  UNITNUM="$unit" FOBNUM="$fob" npx playwright test addfob $debug
}

main ${1+"$@"}
