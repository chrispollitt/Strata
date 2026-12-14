#!/bin/bash
# bin/lib/Strata/Data.pm: the Key Log holder check behind the warnings of unit-query.pl.
source "$(dirname "$0")/lib.sh"
scratch
if ! command -v perl >/dev/null; then echo "  skip (no perl)"; exit 0; fi

check() { perl -I"$repo/bin/lib" -MStrata::Data=key_holder_warning -e '
  my %suites = map { $_ => 1 } qw(101 102 202 314);
  my $w = key_holder_warning($ARGV[0], $ARGV[1], \%suites);
  print defined $w ? $w : "OK";' -- "$@"; }

echo "no warning"
for holder in 101 202 314 " 102 " Garbage Elevator "Fire Department" Telus "" ; do
  assert_eq "holder [$holder] is fine" "OK" "$(check 7 "$holder")"
done
assert_eq "an unset holder is fine" "OK" "$(perl -I"$repo/bin/lib" -MStrata::Data=key_holder_warning -e 'print defined(key_holder_warning(7, undef, {})) ? "W" : "OK"')"

echo "warning"
assert_contains "a number that is not a suite (the key number typed in the Suite column)" \
  "key 198 is assigned to '198', which is not a suite of this building" "$(check 198 198)"
assert_contains "... and says what to do" "fix the Suite cell in the Key Log" "$(check 198 198)"
assert_contains "a suite with a stray character is read as the suite" "key 5 is assigned to '202?', which is read as suite 202" "$(check 5 '202?')"
assert_contains "a four-digit number" "not a suite" "$(check 9 1234)"
assert_contains "a suite of another floor that does not exist" "not a suite" "$(check 9 415)"

echo "Active column"
inactive() { perl -I"$repo/bin/lib" -MStrata::Data=is_inactive -e 'print is_inactive($ARGV[0]) ? "retired" : "active"' -- "$@"; }
for v in n N " n " no NO; do assert_eq "[$v] retires the key" retired "$(inactive "$v")"; done
for v in "" " " y Y yes x nn none; do assert_eq "[$v] keeps the key" active "$(inactive "$v")"; done
assert_eq "no Active cell at all keeps the key" active "$(perl -I"$repo/bin/lib" -MStrata::Data=is_inactive -e 'print is_inactive(undef) ? "retired" : "active"')"
finish
