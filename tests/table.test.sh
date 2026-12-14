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
run() { out="$(env -u COLUMNS "$@" perl -I"$lib" -e "$prog" 2>"$T/err")"; rc=$?; err="$(cat "$T/err")"; }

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

echo "wrapping to the terminal width"
wrapprog='use utf8; binmode(STDOUT, ":utf8"); use Strata::Table qw(render_box);
my @h = ("Unit", "Owner", "Fobs", "Notes");
my @r = (["101", "Dwayne Finlayson", "64,65,66,132,133,134,135", "a rather long note about this unit that needs wrapping"], ["102", "Côté, Éric", "(none)", "short"]);
my $w = shift; print render_box(\@h, \@r, $w eq "none" ? undef : $w);'
wrap() { out="$(env -u COLUMNS perl -I"$lib" -e "$wrapprog" -- "$@" 2>"$T/err")"; rc=$?; err="$(cat "$T/err")"; }
longest() { perl -CS -lne '$m = length if length > $m; END { print $m }' <<<"$1"; }
rules() { grep -c '^+' <<<"$1"; }

wrap none
assert_eq "no width: nothing is wrapped (4 lines + rules)" "3" "$(rules "$out")"
assert_contains "no width: a long value stays on one line" "| a rather long note about this unit that needs wrapping |" "$out"
wrap 60
assert_status "width 60 fits" 0 $rc
assert_eq "wrapped to exactly this layout" '+------+----------------+----------------+-----------------+
| Unit | Owner          | Fobs           | Notes           |
+------+----------------+----------------+-----------------+
| 101  | Dwayne         | 64,65,66,132,  | a rather long   |
|      | Finlayson      | 133,134,135    | note about this |
|      |                |                | unit that needs |
|      |                |                | wrapping        |
+------+----------------+----------------+-----------------+
| 102  | Côté, Éric     | (none)         | short           |
+------+----------------+----------------+-----------------+' "$out"
for w in 60 55 50 45 41 40; do
  wrap $w
  assert_status "width $w: fits" 0 $rc
  [[ $rc -ne 0 ]] || assert_eq "width $w: no line is longer" "ok" "$([[ $(longest "$out") -le $w ]] && echo ok || echo "too long: $(longest "$out")")"
done
wrap 60
assert_eq "wrapped rows are separated by rules (header, under it, between rows, bottom)" "4" "$(rules "$out")"
assert_contains "a comma list breaks after a comma" "64,65,66,132," "$out"
assert_contains "... and goes on below" "133,134,135" "$out"
wrap 40
assert_status "the narrowest width that works (every column at its longest piece)" 0 $rc
wrap 39
assert_nonzero "one column less is an error" $rc
assert_contains "... that says how wide it must be" "the terminal is 39 columns wide but this table needs at least 40" "$err"

echo "too narrow for print_rows: error and exit"
run STRATA_TABLE=box COLUMNS=30
assert_status "exits 1" 1 $rc
assert_eq "prints no table" "" "$out"
assert_contains "names the problem" "needs at least" "$err"
assert_contains "... and what to do" "widen the terminal, or use STRATA_TABLE=plain" "$err"
run STRATA_TABLE=box COLUMNS=40
assert_status "wide enough: exits 0" 0 $rc
assert_eq "every line fits COLUMNS=40" "ok" "$([[ $(longest "$out") -le 40 ]] && echo ok || echo no)"
run STRATA_TABLE=box
assert_eq "piped without COLUMNS: no limit and no wrapping" "1" "$(grep -c 'Côté, Éric' <<<"$out")"

echo "terminal width"
tw() { env -u COLUMNS "$@" perl -I"$lib" -MStrata::Table=terminal_width -e 'print terminal_width()' </dev/null 2>/dev/null; }
assert_eq "COLUMNS is used" "77" "$(tw COLUMNS=77)"
assert_eq "a COLUMNS that is not a number is ignored" "ok" "$(w="$(tw COLUMNS=abc)"; [[ $w =~ ^[1-9][0-9]*$ ]] && echo ok || echo "[$w]")"
assert_eq "COLUMNS=0 is ignored" "ok" "$(w="$(tw COLUMNS=0)"; [[ $w =~ ^[1-9][0-9]*$ && $w != 0 ]] && echo ok || echo "[$w]")"

echo "paging"
page() { env "$@" perl -I"$lib" -MStrata::Table=page_text -e 'page_text("line1\nline2\n")' 2>/dev/null; }
out="$(page STRATA_PAGER="cat > $T/paged")"
assert_eq "STRATA_PAGER receives the text" $'line1\nline2' "$(cat "$T/paged")"
assert_eq "... and nothing is printed directly" "" "$out"
rm -f "$T/paged"
page STRATA_PAGER= PAGER="cat > $T/paged2" >/dev/null
assert_eq "STRATA_PAGER (even empty) wins over PAGER: no paging" "no" "$([[ -e $T/paged2 ]] && echo yes || echo no)"
page PAGER="cat > $T/paged3" >/dev/null
assert_eq "PAGER is used when STRATA_PAGER is not set" $'line1\nline2' "$(cat "$T/paged3" 2>/dev/null)"
assert_eq "STRATA_PAGER=off prints directly" $'line1\nline2' "$(page STRATA_PAGER=off)"
assert_eq "a pager that does not exist: prints directly" $'line1\nline2' "$(page STRATA_PAGER=no-such-pager-xyz)"
assert_eq "... also when it is written with shell syntax" $'line1\nline2' "$(page "STRATA_PAGER=no-such-pager-xyz | cat")"
less_stub="$T/lessdir"; mkdir -p "$less_stub"; printf '#!/bin/bash\necho "LESS=$LESS" > "%s/less.env"; cat > "%s/less.in"\n' "$T" "$T" > "$less_stub/less"; chmod +x "$less_stub/less"
page STRATA_PAGER= PAGER= PATH="$less_stub:$PATH" >/dev/null
out="$(env -u STRATA_PAGER -u PAGER -u LESS PATH="$less_stub:$PATH" perl -I"$lib" -MStrata::Table=page_text -e 'page_text("a\nb\n")')"
assert_eq "the default pager is less" $'a\nb' "$(cat "$T/less.in" 2>/dev/null)"
assert_eq "... run so that a short table just appears (-FRX)" "LESS=-FRX" "$(cat "$T/less.env" 2>/dev/null)"

echo "keeping the field names on screen while scrolling"
hdr() { env -u COLUMNS perl -I"$lib" -MStrata::Table=render_box -e 'my @h = @ARGV[1..2]; my @r = (["604-555-0101", "aaa bbb ccc ddd eee fff ggg hhh iii jjj kkk"]); print Strata::Table::_header_lines(render_box(\@h, \@r, $ARGV[0] eq "none" ? undef : $ARGV[0]))' -- "$@"; }
assert_eq "a header on one line is 3 lines (rule, names, rule)" 3 "$(hdr none Phone Notes)"
assert_eq "a header that wraps counts every line" 4 "$(hdr 24 'Owner phone number' Notes)"
lessdir="$T/lessdir2"; mkdir -p "$lessdir"
cat > "$lessdir/less" <<STUB
#!/bin/bash
if [[ \$1 == --version ]]; then echo "less \${FAKE_LESS_VERSION:-633}"; exit 0; fi
echo "\$*" > "$T/less.args"; cat > "$T/less.in"
STUB
chmod +x "$lessdir/less"
locked() { rm -f "$T/less.args"; env -u STRATA_PAGER -u PAGER PATH="$lessdir:$PATH" "$@" perl -I"$lib" -MStrata::Table=page_text -e 'page_text("t\n", $ARGV[0])' -- "${HDR-3}" >/dev/null 2>&1; cat "$T/less.args" 2>/dev/null; }
assert_contains "less 633: the first 3 lines are locked" "--header=3" "$(locked FAKE_LESS_VERSION=633)"
assert_contains "less 630 is the first version that can" "--header=3" "$(locked FAKE_LESS_VERSION=630)"
assert_not_contains "less 590 cannot: no option is added" "--header" "$(locked FAKE_LESS_VERSION=590)"
assert_contains "a header of 4 lines" "--header=4" "$(HDR=4 locked FAKE_LESS_VERSION=633)"
assert_not_contains "no header lines: nothing to lock" "--header" "$(HDR=0 locked FAKE_LESS_VERSION=633)"
assert_contains "less with options of its own keeps them" "-S --header=3" "$(locked STRATA_PAGER="less -S" FAKE_LESS_VERSION=633)"
assert_not_contains "a pager that is not less gets no less option" "--header" "$(locked STRATA_PAGER="cat > $T/other" FAKE_LESS_VERSION=633)"
assert_not_contains "a pipeline is left alone" "--header" "$(locked STRATA_PAGER="less | cat" FAKE_LESS_VERSION=633)"

echo "bad setting"
run STRATA_TABLE=fancy
assert_nonzero "an unknown STRATA_TABLE is an error" $rc
assert_contains "... that names the choices" "auto, pager, box or plain" "$err"

echo "default plain row"
out="$(STRATA_TABLE=plain perl -I"$lib" -MStrata::Table=print_rows -e 'print_rows(header => ["A","B"], rows => [["x","y"]])')"
assert_eq "cells joined by one space under the header" $'A B\nx y' "$out"
finish
