#!/bin/bash
#
# Fetch the meeting minutes from email, copy them to the website and file them in OneDrive.
# Usage: copy-minutes-to-website.sh [any-arg]    (any argument = skip the email fetch and just process ~/Downloads)
#
# A minutes PDF stays in ~/Downloads under its original name until BOTH the upload and the
# OneDrive copy have worked, so a failed run is simply retried by the next one.

# Catch errors
prog_name="${0##*/}"
function trap_error () {
  local name="$prog_name"        # name of the script
  local lastline="$1"            # arg 1: last line of error occurence
  local lastcmd="$2"             # arg 2: last cmd
  local lasterr="$3"             # arg 3: error code of last cmd
  echo "${name}: line ${lastline}: cmd='${lastcmd}' status=${lasterr}"
  exit 1
}
trap 'trap_error ${LINENO} "${BASH_COMMAND}" "${PIPESTATUS[*]}"' ERR
set -E

host2u="whatwelo@whatwelove.org"
webroot="/home/whatwelo/www/landmarkcourt/www/owners"
ldir=~/OneDrive/!Shared/Strata/minutes

iso8601_regex="^[0-9]{4}-[0-9]{2}-[0-9]{2}$"

# save pdf to Downloads (run from the script's own directory, however it was started)
cd "$(dirname "${BASH_SOURCE[0]}")"
if [[ -z $1 ]]; then
  ./check_email.pl
  # The web host wants MFA.  ssh-wwl (net-login) logs in and answers the code prompt from the vault, which lets the scp calls
  # below through.  -o BatchMode=no because ~/.ssh/config has BatchMode yes for this host and that would stop it answering.
  ssh-wwl -o BatchMode=no id
fi

# process files
cd ~/Downloads
[[ -d $ldir ]] || { echo "no such directory: $ldir"; exit 1; }
shopt -s nullglob                # no match = empty list, not the literal pattern
files=(VR0180-*inutes.pdf)
if (( ${#files[@]} == 0 )); then
  echo "no minutes in ~/Downloads"
  exit 0
fi

for file in "${files[@]}"; do
  # exist
  if [[ ! -s $file ]]; then
    echo "empty file: $file"
    continue
  fi

  # Annual or Special General Meeting, or Council Meeting
  if [[ $file == *AGM* ]]; then
    rdir="Annual-General-Meetings"; mtype2="agm"
  elif [[ $file == *SGM* ]]; then
    rdir="Annual-General-Meetings"; mtype2="sgm"
  elif [[ $file == *GM* ]]; then
    echo "unknown GM type: $file"
    continue
  else
    rdir="Council-Minutes"; mtype2="council"
  fi

  # name without the VR0180- prefix; it starts with the meeting date
  name="${file#VR0180-}"
  date="${name:0:10}"
  if [[ ! $date =~ $iso8601_regex ]]; then
    echo "Invalid date: $date ($file)"
    continue
  fi
  target="${date}-${mtype2}-minutes.pdf"
  echo "$mtype2 file=$file -> $target"

  # Already filed with identical content (e.g. the PDF is still in the inbox and was fetched again)?
  if [[ -e $ldir/$target ]]; then
    if cmp -s "$file" "$ldir/$target"; then
      echo "  already filed, removing the duplicate download"
      rm "$file"
      continue
    fi
    echo "  $target exists in OneDrive but differs: replacing it with this version"
  fi

  # copy to web, then file in OneDrive; only then is the download removed
  scp "$file" "$host2u:$webroot/$rdir/$target"
  mv "$file" "$ldir/$target"
done

# scp 2022-02-28 VR180 Landmark Court 2022 Annual General Meeting Minutes.pdf
#   whatwelo@whatwelove.org:/home/whatwelo/
#   /cygdrive/z/public_html/landmarkcourt/www/owners/Annual-General-Meetings
#   2022-02-28-agm-minutes.pdf
# mv 2022-02-28 VR180 Landmark Court 2022 Annual General Meeting Minutes.pdf
#   ~/OneDrive/!Shared/Strata/minutes
#   2022-02-28-agm-minutes.pdf
