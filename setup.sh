#!/bin/bash
# Install (or just check) what the Strata scripts need beyond a standard system.
#
#   ./setup.sh               install what can be installed, then report what is still missing
#   ./setup.sh --check       install nothing, only report (exit status 1 if something needed is missing)
#   ./setup.sh --no-node     skip the node packages and the Playwright browser
#   ./setup.sh --no-perl     skip the Perl modules
#
# What it does:
#   1. checks the tools the scripts call (git, node 18+, npm, perl, ssh, scp, and your own auth and ssh-wwl;
#      adb and psql are only needed by program_enterphone.sh and check_garbage.sh)
#   2. npm install in enterphone-display/ and webautomation/, then `npx playwright install chromium` (for add_fob.sh)
#   3. checks the Perl modules and installs the missing CPAN ones with cpanm (a list is printed if cpanm is missing):
#      Modern::Perl experimental DBI DBD::CSV DBD::Pg Net::IMAP::Simple Email::MIME File::Slurp Text::CSV
#      and, optional, Term::TablePrint (the table viewer that csvsql uses; the query scripts fall back to a box without it)
#   4. checks your own modules in ~/user_perl (Excel2CSV, CygPath) and Win32::OLE, which Excel2CSV uses to drive Excel:
#      those are not on CPAN, so they can only be reported.
# It never touches the vault, the phone, the web host or the database. Safe to run again.

usage() { sed -n '2,/^# It never/s/^# \{0,1\}//p' "${BASH_SOURCE[0]}" >&2; exit "${1:-2}"; }

here="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
check_only=0 do_node=1 do_perl=1
for arg in "$@"; do
  case $arg in
    --check)   check_only=1 ;;
    --no-node) do_node=0 ;;
    --no-perl) do_perl=0 ;;
    -h|--help) usage 0 ;;
    *) echo "setup.sh: unknown option '$arg'" >&2; usage ;;
  esac
done

have()  { command -v "$1" >/dev/null 2>&1; }
ok()    { printf '  ok       %s\n' "$*"; }
miss()  { printf '  MISSING  %s\n' "$*"; }
note()  { printf '  note     %s\n' "$*"; }
todo=()                                   # what the scripts need and is still missing
fail()  { todo+=("$1"); miss "$2"; }

# ---------------------------------------------------------------- 1. tools
echo "Tools"
for t in git node npm npx perl ssh scp; do
  if have "$t"; then ok "$t"; else fail "$t" "$t"; fi
done
if have node; then
  major="$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null)"
  if [[ $major =~ ^[0-9]+$ ]] && (( major >= 18 )); then ok "node is version $major (18 or newer)"
  else fail "node 18+" "node 18 or newer (this is: ${major:-unknown})"; fi
fi
# yours, not installable from here
if have auth;     then ok "auth (the vault tool)";  else fail "auth" "auth: the vault tool, expected in /usr/local/bin"; fi
if have ssh-wwl;  then ok "ssh-wwl (web host login)";   else fail "ssh-wwl" "ssh-wwl: the web host's MFA ssh login (a link to net-login), expected in /usr/local/bin"; fi
if have adb || [[ -x "/cygdrive/c/Program Files (x86)/Minimal ADB and Fastboot/adb.exe" ]]; then ok "adb"
else miss "adb (only for program_enterphone.sh): Minimal ADB and Fastboot, or Android platform-tools"; fi
if have psql; then ok "psql"; else miss "psql (only for check_garbage.sh): the PostgreSQL client"; fi

# ---------------------------------------------------------------- 2. node packages
if (( do_node )); then
  echo "Node packages"
  for d in enterphone-display webautomation; do
    if (( ! check_only )) && have npm; then
      echo "  ... npm install in $d"
      (cd "$here/$d" && npm install --no-audit --no-fund >/dev/null 2>&1) || note "npm install failed in $d (run it by hand to see why)"
    fi
    if [[ -d $here/$d/node_modules ]]; then ok "$d/node_modules"; else fail "npm install in $d" "$d/node_modules: run 'npm install' there"; fi
  done
  if (( ! check_only )) && have npx && [[ -d $here/webautomation/node_modules ]]; then
    echo "  ... Playwright's Chromium (for add_fob.sh; skipped by npm if it is already there)"
    (cd "$here/webautomation" && npx playwright install chromium >/dev/null 2>&1) \
      && ok "Playwright Chromium" || fail "playwright install chromium" "Playwright Chromium: run 'npx playwright install chromium' in webautomation"
  fi
fi

# ---------------------------------------------------------------- 3. Perl modules
if (( do_perl )) && have perl; then
  echo "Perl modules"
  # ~/.bash_profile puts ~/user_perl on PERL5LIB; do the same here so that the check sees what the scripts will see
  if [[ -d $HOME/user_perl ]]; then
    case ":${PERL5LIB:-}:" in
      *":$HOME/user_perl:"*) ;;
      *) note "PERL5LIB does not include ~/user_perl: add  export PERL5LIB=\$HOME/user_perl  to ~/.bash_profile (the scripts need it to find Excel2CSV)" ;;
    esac
    export PERL5LIB="$HOME/user_perl${PERL5LIB:+:$PERL5LIB}"
  fi
  has_mod() { perl "-M$1" -e1 >/dev/null 2>&1; }

  need=(Modern::Perl experimental DBI DBD::CSV DBD::Pg Net::IMAP::Simple Email::MIME File::Slurp Text::CSV)
  want=(Term::TablePrint)
  lacking=() lacking_want=()
  for m in "${need[@]}"; do has_mod "$m" || lacking+=("$m"); done
  for m in "${want[@]}"; do has_mod "$m" || lacking_want+=("$m"); done

  if (( ${#lacking[@]} + ${#lacking_want[@]} > 0 && ! check_only )); then
    if have cpanm; then
      (( ${#lacking[@]} )) && { echo "  ... cpanm ${lacking[*]}"; cpanm --notest "${lacking[@]}" >/dev/null 2>&1; }
      (( ${#lacking_want[@]} )) && { echo "  ... cpanm ${lacking_want[*]}"; cpanm --notest "${lacking_want[@]}" >/dev/null 2>&1; }
    else
      note "cpanm is not installed: run  cpan -i ${lacking[*]} ${lacking_want[*]}   (or install App::cpanminus first)"
    fi
  fi
  for m in "${need[@]}"; do
    if has_mod "$m"; then ok "$m"
    elif [[ $m == DBD::Pg ]]; then fail "$m" "$m (building it usually needs the PostgreSQL development files: on Cygwin  apt-cyg install libpq-devel)"
    else fail "$m" "$m: install it with  cpanm $m"; fi
  done
  for m in "${want[@]}"; do
    if has_mod "$m"; then ok "$m (optional)"; else note "$m is not installed (optional: without it the query scripts show a plain box table)"; fi
  done

  # yours: not on CPAN
  for m in Excel2CSV CygPath; do
    if has_mod "$m"; then ok "$m (~/user_perl)"; else fail "$m" "$m: your own module, expected in ~/user_perl (and ~/user_perl on PERL5LIB)"; fi
  done
  if has_mod Win32::OLE; then ok "Win32::OLE (Excel2CSV drives Excel through it)"
  else fail "Win32::OLE" "Win32::OLE: needed by Excel2CSV, which also needs Excel on Windows"; fi
fi

# ---------------------------------------------------------------- summary
echo
if (( ${#todo[@]} )); then
  echo "Still missing: ${todo[*]}"
  exit 1
fi
echo "Everything the scripts need is in place."
