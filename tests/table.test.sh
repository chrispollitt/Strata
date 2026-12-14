#!/bin/bash
# bin/lib/Strata/Table.pm: the table output of unit-query.pl and fob-log-query.pl (plain when piped, a box, the interactive viewer).
source "$(dirname "$0")/lib.sh"
scratch
if ! command -v perl >/dev/null; then echo "  skip (no perl)"; exit 0; fi

# A stand-in Term::TablePrint (the real one is interactive), and one that "is not installed".
mkdir -p "$T/with/Term" "$T/without/Term"
cat > "$T/with/Term/TablePrint.pm" <<'PM'
package Term::TablePrint;
sub print_table { my $t = shift; print "VIEWER ", scalar(@$t), " rows: ", join("|", @{ $t->[0] }), "\n"; }
1;
PM
printf 'package Term::TablePrint;\ndie "not installed";\n1;\n' > "$T/without/Term/TablePrint.pm"

lib="$repo/bin/lib"
# run [env...] -- perl-code : the code can call print_rows(...); output (stdout) is captured, stderr goes to $err
prog='use utf8; binmode(STDOUT, ":utf8"); use Strata::Table qw(print_rows);
print_rows(header => ["Unit","Owner","Phone"],
           rows => [["101","Côté, Éric","604-555-0101"], ["102","","000-000-0000"], ["103",undef,"a b"]],
           plain_header => "UNI OWNER PHONE",
           plain_row => sub { "$_[0][0]|" . ($_[0][1] // "") . "|$_[0][2]" });'
run() { out="$(env "$@" perl -I"$lib" -e "$prog" 2>"$T/err")"; rc=$?; err="$(cat "$T/err")"; }

echo "plain (piped, as the scripts have always printed)"
run STRATA_TABLE=auto
assert_status "exits 0" 0 $rc
assert_eq "the plain text is exactly the script's own format" $'UNI OWNER PHONE\n101|Côté, Éric|604-555-0101\n102||000-000-0000\n103||a b' "$out"
run STRATA_TABLE=plain
assert_contains "STRATA_TABLE=plain says the same" "UNI OWNER PHONE" "$out"

echo "box"
run STRATA_TABLE=box
assert_status "exits 0" 0 $rc
assert_eq "a boxed table, columns padded to the widest cell (accents count as one character)" '+------+------------+--------------+
| Unit | Owner      | Phone        |
+------+------------+--------------+
| 101  | Côté, Éric | 604-555-0101 |
| 102  |            | 000-000-0000 |
| 103  |            | a b          |
+------+------------+--------------+' "$out"
widths="$(perl -CS -lne 'print length' <<<"$out" | sort -u | wc -l)"
assert_eq "every line is the same width (in characters)" 1 "$widths"
out="$(STRATA_TABLE=box perl -I"$lib" -MStrata::Table=print_rows -e 'print_rows(header => ["A"], rows => [["x\ny\tz"]])')"
assert_contains "a newline or tab inside a cell becomes a space" "| x y z |" "$out"

echo "viewer (Term::TablePrint)"
run STRATA_TABLE=pager PERL5LIB="$T/with"
assert_contains "the viewer gets the header and all the rows" "VIEWER 4 rows: Unit|Owner|Phone" "$out"
run STRATA_TABLE=pager PERL5LIB="$T/without"
assert_contains "without the module a box is shown instead" "| Unit | Owner" "$out"
assert_contains "... and it says why" "Term::TablePrint is not installed" "$err"

echo "bad setting"
run STRATA_TABLE=fancy
assert_nonzero "an unknown STRATA_TABLE is an error" $rc
assert_contains "... that names the choices" "auto, pager, box or plain" "$err"

echo "default plain row"
out="$(STRATA_TABLE=plain perl -I"$lib" -MStrata::Table=print_rows -e 'print_rows(header => ["A","B"], rows => [["x","y"]])')"
assert_eq "cells joined by one space under the header" $'A B\nx y' "$out"
finish
