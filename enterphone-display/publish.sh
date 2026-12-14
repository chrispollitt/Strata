#!/bin/bash
# Rebuild the directory image and copy it to the Pi.
# Usage: publish.sh [user@]pi-host   (default: pi@enterphone)
host="${1:-pi@enterphone}"
dest=/var/lib/enterphone-display/directory.png

cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1
[[ -d node_modules ]] || { echo "publish.sh: run 'npm install' in $PWD first" >&2; exit 1; }

node directory.mjs --cols 3 --out directory || exit 1

# Copy under another name, then rename on the Pi, so display.py never sees a half-written image.
scp directory.png "$host:$dest.new" || exit 1
ssh "$host" mv -f "$dest.new" "$dest" || exit 1
