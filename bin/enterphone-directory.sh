#!/bin/bash
# Build the enterphone directory from Contacts & Roles.xlsx, for paper or for the e-ink panel.
#
#   enterphone-directory.sh print [--xlsx file] [--out file.pdf] [--no-open]
#       Printable inset (PDF), written next to Contacts & Roles.xlsx unless --out says otherwise, then opened
#       in your PDF viewer (--no-open skips that). Print it at 100% on Letter and cut along the borders.
#   enterphone-directory.sh panel [--yes] [user@host]
#       Build the e-ink image, open it for you to check, and ask before copying it to the Raspberry Pi,
#       which redraws the panel if the image changed. --yes skips the check (for unattended runs only).
#       Without a terminal to ask on and without --yes it builds the image and stops.
#       The host defaults to $ENTERPHONE_DISPLAY_HOST, then to pi@enterphone.
#   enterphone-directory.sh panel --build-only
#       Build enterphone-display/directory.png but neither open nor copy it.
#
# Both modes call the node scripts in ../enterphone-display (run 'npm install' there once). Names that do not follow the
# naming convention, and suites with no name yet, are reported as warnings.

usage() { sed -n '2,/^$/s/^# \{0,1\}//p' "${BASH_SOURCE[0]}" >&2; exit "${1:-2}"; }

here="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
ed="$here/../enterphone-display"

# Under Cygwin node is the Windows build, which cannot read /home/... paths: hand it Windows-style ones.
winpath() { if command -v cygpath >/dev/null; then cygpath -m "$1"; else printf '%s\n' "$1"; fi; }

# Open a file in the default viewer, whichever system this is.
open_file() {
  local f=$1
  if   command -v cygstart >/dev/null; then cygstart "$f"
  elif command -v xdg-open >/dev/null; then xdg-open "$f" >/dev/null 2>&1 &
  elif command -v open     >/dev/null; then open "$f"
  elif command -v cmd.exe  >/dev/null; then cmd.exe /c start "" "$(winpath "$f")" >/dev/null
  else echo "enterphone-directory.sh: no way to open $f here; open it yourself" >&2; return 1
  fi
}

[[ $# -ge 1 ]] || usage
mode=$1; shift

case $mode in
  -h|--help|help) usage 0 ;;
  print|panel) ;;
  *) echo "enterphone-directory.sh: unknown mode '$mode' (use print or panel)" >&2; usage ;;
esac

command -v node >/dev/null || { echo "enterphone-directory.sh: node is not installed" >&2; exit 1; }
[[ -d $ed/node_modules ]] || { echo "enterphone-directory.sh: run 'npm install' in $ed first" >&2; exit 1; }

case $mode in
  print)
    args=() open=1
    while [[ $# -gt 0 ]]; do
      case $1 in
        --no-open) open=0; shift ;;
        --xlsx|--out) [[ $# -ge 2 ]] || usage; args+=("$1" "$(winpath "$2")"); shift 2 ;;
        *) args+=("$1"); shift ;;
      esac
    done
    log="$(mktemp)" || exit 1
    trap 'rm -f "$log"' EXIT
    node "$(winpath "$ed/inset.mjs")" "${args[@]}" | tee "$log"
    [[ ${PIPESTATUS[0]} -eq 0 ]] || exit 1
    # inset.mjs ends with "<n> entries, <n> rows -> <pdf>"
    pdf="$(sed -n 's/^.* rows -> //p' "$log" | tail -n 1)"
    [[ -n $pdf ]] || { echo "enterphone-directory.sh: could not tell where the PDF went" >&2; exit 1; }
    [[ $open -eq 0 ]] || open_file "$pdf" || true
    ;;
  panel)
    if [[ ${1:-} == --build-only ]]; then
      [[ $# -eq 1 ]] || usage
      cd "$ed" && exec node directory.mjs --cols 3 --out directory
    fi
    yes=0
    [[ ${1:-} != --yes ]] || { yes=1; shift; }
    [[ $# -le 1 ]] || usage
    host="${1:-${ENTERPHONE_DISPLAY_HOST:-pi@enterphone}}"

    ( cd "$ed" && node directory.mjs --cols 3 --out directory ) || exit 1
    png="$ed/directory.png"

    if [[ $yes -eq 0 ]]; then
      # Human in the loop: look at exactly the image that would go to the panel before it is sent.
      tty="${ENTERPHONE_TTY:-/dev/tty}"   # overridable so the prompt can be tested
      if ! { exec 3<"$tty"; } 2>/dev/null; then
        echo "enterphone-directory.sh: no terminal to ask on, so nothing was sent (built $png). Use --yes to send unattended." >&2
        exit 1
      fi
      open_file "$png" || true
      read -r -u 3 -p "Does the image look right? Send it to $host? [y/N] " answer
      exec 3<&-
      case $answer in
        [yY]|[yY][eE][sS]) ;;
        *) echo "Not sent. The image is $png"; exit 1 ;;
      esac
    fi
    exec "$ed/publish.sh" --no-build "$host"
    ;;
esac
