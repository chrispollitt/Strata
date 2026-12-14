#!/bin/bash
# Add a fob to a unit in the MESH admin site (the Playwright "addfob" test in ../webautomation).
# Usage: add_fob.sh UNIT FOB [debug]     UNIT is the suite (101-114, 201-214, 301-314) or a name such as Garbage, NOT the buzz code
# Needs: node, `npm install` once in ../webautomation, and the MESH web login in the `auth` vault (https mesh landmark).

function main {
  local unit="${1?1st arg must be Unit (not BuzzCode!)}"
  local fob="${2?2nd arg must be FobNumber}"
  local debug="${3+--debug}"
  local dir
  dir="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../webautomation"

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
  [[ -d node_modules ]] || { echo "run 'npm install' in $PWD first"; return 1; }

  # The MESH login comes from the vault here (not inside the test): LOGIN, a tab, then the password.
  local creds user pass
  creds="$(auth get https mesh landmark --with-login)" || { echo "cannot get the MESH login from auth"; return 1; }
  IFS=$'\t' read -r user pass <<<"$creds"  # allowlist secret: reads the login from the vault, no literal
  [[ -n $user && -n $pass ]] || { echo "auth returned no MESH login"; return 1; }

  MESH_USER="$user" MESH_PASS="$pass" UNITNUM="$unit" FOBNUM="$fob" npx playwright test addfob $debug
}

main ${1+"$@"}
