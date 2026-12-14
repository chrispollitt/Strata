#!/bin/bash
# Copy the Welcome Brochure PDF to the website.
set -e

host="whatwelo@whatwelove.org"
src=~/OneDrive/'!CP+MH/Strata/Strata Documents/Welcome Brochure/Welcome Brochure - Landmark Court.pdf'
dest="/home/whatwelo/www/landmarkcourt/www/owners/Bylaws-Rules-Etc/VR180 - Welcome Brochure.pdf"

[[ -s $src ]] || { echo "no such file: $src"; exit 1; }

# The web host wants MFA: ssh-wwl (net-login) logs in and answers the code prompt from the vault (as copy-minutes-to-website.sh does).
# -o BatchMode=no because ~/.ssh/config has BatchMode yes for this host and that would stop it answering.
ssh-wwl -o BatchMode=no id

# -s: the SFTP protocol (the default in recent OpenSSH), so the remote name is taken as written: no shell, no backslash escapes
scp -s "$src" "$host:$dest"
