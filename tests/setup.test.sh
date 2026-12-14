#!/bin/bash
# setup.sh with stand-in tools: what it checks, what it installs, what it only reports, and its exit status.
source "$(dirname "$0")/lib.sh"
scratch

# a fake repo: setup.sh plus the two folders it installs into
mkdir -p "$T/repo/enterphone-display" "$T/repo/webautomation" "$T/home"
cp "$repo/setup.sh" "$T/repo/"
export LOG="$T/log" HOME="$T/home" PERL5LIB=""

for tool in git ssh scp auth ssh-wwl adb psql; do stub "$tool" 'exit 0'; done
stub node 'if [[ $1 == -p ]]; then echo "${NODE_MAJOR:-20}"; fi'
stub npm 'echo "npm $* in $(basename "$PWD")" >> "$LOG"; if [[ -n $NPM_FAIL ]]; then exit 1; fi; mkdir -p node_modules'
stub npx 'echo "npx $* in $(basename "$PWD")" >> "$LOG"; [[ -z $NPX_FAIL ]]'
# perl -MName -e1 : fails for the names in $MISSING until cpanm "installs" them
stub perl 'm=${1#-M}; [[ " $MISSING " == *" $m "* && " $(cat "$INSTALLED" 2>/dev/null) " != *" $m "* ]] && exit 1; exit 0'
stub cpanm 'echo "cpanm $*" >> "$LOG"; [[ -z $CPANM_FAIL ]] || exit 1; for a in "$@"; do [[ $a == -* ]] || echo "$a" >> "$INSTALLED"; done'
export INSTALLED="$T/installed"
export PATH="$T/stubs:/usr/bin:/bin"

run() { rm -f "$LOG" "$INSTALLED"; touch "$LOG"; out="$(bash "$T/repo/setup.sh" "$@" 2>&1)"; rc=$?; log="$(cat "$LOG")"; }
fresh() { rm -rf "$T/repo/enterphone-display/node_modules" "$T/repo/webautomation/node_modules"; }

echo "everything present, first run"
fresh; run
assert_status "exits 0" 0 $rc
assert_contains "npm install in enterphone-display" "npm install --no-audit --no-fund in enterphone-display" "$log"
assert_contains "npm install in webautomation" "npm install --no-audit --no-fund in webautomation" "$log"
assert_contains "Playwright's Chromium is installed from webautomation" "npx playwright install chromium in webautomation" "$log"
assert_not_contains "no Perl module is installed when none is missing" "cpanm" "$log"
assert_contains "it says so" "Everything the scripts need is in place" "$out"

echo "--check installs nothing"
run --check
assert_status "node_modules are there from the last run: exits 0" 0 $rc
assert_eq "nothing was run" "" "$log"
fresh; run --check
assert_status "missing node_modules: exits 1" 1 $rc
assert_contains "... and says what to do" "run 'npm install' there" "$out"
assert_eq "... without running npm" "" "$log"

echo "tools"
rm "$T/stubs/auth"; fresh; run
assert_status "no auth: exits 1" 1 $rc
assert_contains "... and names it" "auth: the vault tool" "$out"
stub auth 'exit 0'
rm "$T/stubs/adb"; run
assert_status "no adb: still exits 0 (only program_enterphone.sh needs it)" 0 $rc
assert_contains "... but it is mentioned" "adb (only for program_enterphone.sh)" "$out"
stub adb 'exit 0'
NODE_MAJOR=16 run
assert_status "node 16 is too old: exits 1" 1 $rc
assert_contains "... and says so" "node 18 or newer (this is: 16)" "$out"
if [[ ! -x /usr/bin/node && ! -x /bin/node ]]; then
  mv "$T/stubs/node" "$T/node.away"; run
  assert_status "no node: exits 1" 1 $rc
  mv "$T/node.away" "$T/stubs/node"
fi

echo "node packages"
fresh; NPM_FAIL=1 run
assert_status "a failing npm install: exits 1" 1 $rc
assert_contains "... and says where" "npm install failed in enterphone-display" "$out"
fresh; NPX_FAIL=1 run
assert_status "a failing Chromium download: exits 1" 1 $rc
fresh; run --no-node
assert_eq "--no-node runs no npm or npx" "" "$log"

echo "Perl modules"
MISSING="DBD::Pg" run
assert_status "a missing CPAN module is installed: exits 0" 0 $rc
assert_contains "... with cpanm" "cpanm --notest DBD::Pg" "$log"
MISSING="DBD::Pg" CPANM_FAIL=1 run
assert_status "... and if that fails: exits 1" 1 $rc
assert_contains "... with the hint about the PostgreSQL files" "libpq-devel" "$out"
MISSING="Text::CSV" CPANM_FAIL=1 run
assert_status "any other required module that cannot be installed: exits 1" 1 $rc
assert_contains "... with the command to try" "install it with  cpanm Text::CSV" "$out"
MISSING="Term::TablePrint" CPANM_FAIL=1 run
assert_status "the optional viewer failing to install: still exits 0" 0 $rc
assert_contains "... with a note" "Term::TablePrint is not installed (optional" "$out"
MISSING="Term::TablePrint" run
assert_contains "the optional viewer is installed too" "cpanm --notest Term::TablePrint" "$log"
MISSING="DBD::Pg" run --check
assert_status "--check with a missing module: exits 1" 1 $rc
assert_not_contains "... and installs nothing" "cpanm" "$log"
MISSING="Excel2CSV" run
assert_status "your own Excel2CSV missing: exits 1" 1 $rc
assert_not_contains "... and it is never sent to cpanm" "cpanm" "$log"
assert_contains "... with where it should be" "expected in ~/user_perl" "$out"
MISSING="Win32::OLE" run
assert_status "Win32::OLE missing: exits 1" 1 $rc
run --no-perl
assert_not_contains "--no-perl checks no module" "Perl modules" "$out"
rm "$T/stubs/cpanm"; MISSING="DBD::Pg" run
assert_contains "no cpanm: a command to run by hand is printed" "cpan -i DBD::Pg" "$out"
stub cpanm 'exit 0'

echo "PERL5LIB"
mkdir -p "$T/home/user_perl"
run
assert_contains "~/user_perl exists but is not on PERL5LIB: the fix is shown" "export PERL5LIB=\$HOME/user_perl" "$out"
PERL5LIB="$T/home/user_perl" run
assert_not_contains "... and it is not shown when it is" "PERL5LIB does not include" "$out"

echo "usage"
run --frobnicate
assert_status "an unknown option: usage" 2 $rc
run --help
assert_status "--help exits 0" 0 $rc
assert_contains "--help shows the text" "./setup.sh --check" "$out"
finish
