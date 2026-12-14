#!/bin/bash
# Build the enterphone directory from Contacts & Roles.xlsx, for paper or for the e-ink panel.
#
#   enterphone-directory.sh print [--xlsx file] [--out file.pdf]
#       Printable inset (PDF), written next to Contacts & Roles.xlsx unless --out says otherwise.
#       Print it at 100% on Letter and cut along the borders.
#   enterphone-directory.sh panel [user@host]
#       Build the e-ink image and copy it to the Raspberry Pi, which redraws the panel if the image changed.
#       The host defaults to $ENTERPHONE_DISPLAY_HOST, then to pi@enterphone.
#   enterphone-directory.sh panel --build-only
#       Build enterphone-display/directory.png but do not copy it anywhere.
#
# Both modes call the node scripts in ../enterphone-display (run 'npm install' there once). Names that do not follow the
# naming convention, and suites with no name yet, are reported as warnings.

usage() { sed -n '2,/^$/s/^# \{0,1\}//p' "${BASH_SOURCE[0]}" >&2; exit "${1:-2}"; }

here="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
ed="$here/../enterphone-display"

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
    exec node "$ed/inset.mjs" "$@"
    ;;
  panel)
    if [[ ${1:-} == --build-only ]]; then
      [[ $# -eq 1 ]] || usage
      cd "$ed" && exec node directory.mjs --cols 3 --out directory
    fi
    [[ $# -le 1 ]] || usage
    exec "$ed/publish.sh" "${1:-${ENTERPHONE_DISPLAY_HOST:-pi@enterphone}}"
    ;;
esac
