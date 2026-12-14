#!/bin/bash
# Rebuild the directory image and copy it to the Pi.
# Usage: publish.sh [--no-build] [user@]pi-host   (default: pi@enterphone)
# --no-build copies the existing directory.png as it is (bin/enterphone-directory.sh builds it first so you can check it).
build=1
[[ ${1:-} != --no-build ]] || { build=0; shift; }
host="${1:-pi@enterphone}"
dest=/var/lib/enterphone-display/directory.png

cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1
[[ -d node_modules ]] || { echo "publish.sh: run 'npm install' in $PWD first" >&2; exit 1; }

if [[ $build -eq 1 ]]; then
  node directory.mjs --cols 3 --out directory || exit 1
else
  [[ -f directory.png ]] || { echo "publish.sh: no directory.png to send" >&2; exit 1; }
fi

# Copy under another name, then rename on the Pi, so display.py never sees a half-written image.
scp directory.png "$host:$dest.new" || exit 1
ssh "$host" mv -f "$dest.new" "$dest" || exit 1
