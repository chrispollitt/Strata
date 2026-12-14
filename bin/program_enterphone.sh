#!/bin/bash
#
# Program an enterphone entry by dialling the buzzer from an Android phone over adb.
# Usage: program_enterphone.sh BUZZCODE 10-DIGIT-TEL
# Exit status: 0 only if the enterphone ended the call itself; 1 on bad arguments, no phone, a lost phone,
# a timeout or a keypress (the call is then hung up, and the e-ink display is NOT updated).

PATH="$PATH:/cygdrive/c/Program Files (x86)/Minimal ADB and Fastboot/"

maxwait="${ENTERPHONE_MAXWAIT:-30}"    # seconds to let the call run before hanging up

function main {
  local buzz="${1?1st arg must be BuzzCode (not unit!)}"
  local utel="${2?2nd arg must be local TelNumber}"
  local got tele pass prog endseq dial shown cmd phon d call holder start out
  local -a devices
  local ended=0

  # check the arguments before touching the vault or the phone
  if [[ ! $buzz =~ ^[0-9]+$ ]] || (( 10#$buzz < 555 || 10#$buzz > 965 )); then
    echo "Buzz code, not suite!"
    return 1
  elif [[ ! $utel =~ ^[0-9]{10}$ ]] || [[ $utel == 0* ]]; then
    echo "telno, not acceptable!"
    return 1
  fi

  # the enterphone's own phone number and PIN from the vault: "login, a tab, the secret" (read, not word-split: no globbing)
  got="$(auth get phone lmephone --no-domain --with-login)" || { echo "error: auth has no phone/lmephone record (vault locked?)"; return 1; }
  IFS=$'\t' read -r tele pass <<< "$got"
  [[ -n $pass ]] || read -r tele pass <<< "$got"          # older output: separated by blanks
  if [[ -z $tele || -z $pass ]]; then
    echo "error: auth gave no phone number or PIN for phone/lmephone"
    return 1
  fi
  if [[ $tele == *\'* || $pass == *\'* ]]; then
    echo "error: a quote in the phone number or PIN would break the dial command"
    return 1
  fi

  prog='*11'"$buzz$utel"'#'
  endseq='##'
  dial="$tele,**$pass#,$prog,$endseq"

  adb start-server
  # (tr: the Windows adb ends its lines with CR)
  mapfile -t devices < <(adb devices | tr -d '\r')
  for d in "${devices[@]}"; do
    if [[ $d == *[[:space:]]device && $d != *emulator* ]]; then
      phon="${d%%[[:space:]]*}"
      break
    fi
  done
  if [[ -z $phon ]]; then
    echo "error: no phone attached, exiting"
    return 1
  fi
  echo "phon='$phon'"
  shown="$tele,**xxxxxxxx#,$prog,$endseq"      # the PIN is never shown
  echo "dial='$shown'"
  # url encode hash symbol
  dial="${dial//#/%23}"
  # Make call (async)
  cmd="am start-activity -W -a android.intent.action.CALL -d tel:'$dial' -n com.android.server.telecom/.components.UserCallActivity"
  out="$(adb -s "$phon" shell -T "$cmd" 2>&1)" || { echo "$out"; echo "error: could not start the call"; return 1; }
  [[ -z $out ]] || echo "$out"
  if [[ $out == *Error* ]]; then echo "error: the phone refused the call"; return 1; fi

  # Wait for the enterphone to end the call, a keypress, or the timeout (real seconds)
  echo -n "Calling"
  start=$SECONDS
  while true; do
    if (( SECONDS - start >= maxwait )); then
      echo; echo "Timeout $maxwait sec"
      break
    fi
    echo -n "."
    if [[ -t 0 ]]; then
      # wait up to a second for a key (Enter counts too)
      if IFS= read -r -t 1 -n 1 -s holder; then
        echo; echo "User interrupt"
        break
      fi
    else
      sleep 1
    fi
    call=$(adb -s "$phon" shell dumpsys telecom) || { echo; echo "error: lost the phone"; break; }
    if [[ $call != *state=* ]]; then
      echo; echo "Hungup"
      ended=1
      break
    fi
  done
  echo "Done"
  # Hang up, unless the enterphone already did
  (( ended )) || adb -s "$phon" shell "input keyevent 6"

  if (( ! ended )); then
    echo "The call did not end by itself: check that the entry was programmed."
    echo "(The display was not updated; run enterphone-display/publish.sh when it is.)"
    return 1
  fi
}

# Rebuild the e-ink directory and send it to the Pi (opt in by setting
# ENTERPHONE_DISPLAY_HOST, e.g. pi@enterphone). Edit Contacts & Roles.xlsx first.
# A failure here is reported but does not change this script's exit status.
function update_display {
  [[ -n $ENTERPHONE_DISPLAY_HOST ]] || return 0
  local dir
  dir="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../enterphone-display"
  echo "Updating the enterphone display on $ENTERPHONE_DISPLAY_HOST"
  "$dir/publish.sh" "$ENTERPHONE_DISPLAY_HOST" || echo "warning: display update failed"
}

# Rewrite the printable paper insert (VR180 Enterphone Directory Inset.pdf, next to Contacts & Roles.xlsx), whether or not there is
# a display. Edit Contacts & Roles.xlsx first. A failure here is reported but does not change this script's exit status.
function update_inset {
  local dir
  dir="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/../enterphone-display"
  [[ -d $dir/node_modules ]] || { echo "warning: paper insert not updated (run npm install in $dir)"; return 0; }
  echo "Updating the printable directory insert"
  (cd "$dir" && node inset.mjs) || echo "warning: insert update failed"
}

main ${1+"$@"} && { update_inset; update_display; }

# --------------------------------

# cd ~/OneDrive/!Shared/Strata/docs/tmp
# echo "select owner,buzzer from owners1 where lower(owner) like '%geet%'"|csvsql

# Hayes Commands
# P - Pulse Dial
# T - Touch Tone Dial
# W - Wait for the second dial tone
# R - Reverse to answer-mode after dialing
# @ - Wait for up to 30 seconds for one or more ringbacks
# , - Pause for the time specified in register S8 (usually 2 seconds)
# ; - Remain in command mode after dialing.
# ! - Flash switch-hook (Hang up for a half second, as in transferring a call.)
# L - Dial last number

# 0-9 - Digit
# *#  - Special dial codes
# -() - Ignored

# SUI   BUZ
# 101 = 555
# 314 = 965

# adb -s <serial> shell
# am start-activity -W -a android.intent.action.CALL -d tel:'<phone>,**<pin>%23,*11<buzz><tel>%23,%23%23'

# adb shell pm query-activities -a android.intent.action.CALL -d tel:123 | grep name=
