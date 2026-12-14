package Strata::Table;
# Print a table the way the terminal can best show it (core Perl only, so the helper itself needs no installs):
#   * on a terminal: a boxed ASCII table, long values wrapped so that it fits the terminal width ($COLUMNS, else the
#     terminal's own size), and shown through a pager (less) when it is longer than the screen. If the terminal is too
#     narrow for the table even with everything wrapped, it says so on stderr and exits with status 1.
#   * not on a terminal (a pipe or a file): the plain text the script has always printed, so grep and friends keep working
# STRATA_TABLE=plain|box|pager|auto overrides the choice (auto is the default). 'pager' is Term::TablePrint's interactive
# viewer (as /usr/local/bin/csvsql shows tables), which needs that module and has its own paging.
# The pager is STRATA_PAGER, else PAGER, else less (with -FRX: a table that fits the screen is just printed, and with --header
# the field names stay at the top while the rows scroll). Set STRATA_PAGER=off to switch paging off.
use strict;
use warnings;
use Exporter 'import';
our @EXPORT_OK = qw(print_rows table_mode render_box terminal_width page_text);

# 'plain', 'box' or 'pager'
sub table_mode {
  my $want = lc($ENV{STRATA_TABLE} // 'auto');
  die "STRATA_TABLE must be auto, pager, box or plain (not '$want')\n" unless $want =~ /^(?:auto|pager|box|plain)$/;
  return $want if $want eq 'plain' || $want eq 'box';
  return (-t STDOUT ? 'box' : 'plain') if $want eq 'auto';
  return 'pager' if eval { require Term::TablePrint; 1 };
  warn "Term::TablePrint is not installed; showing a box table instead\n";
  return 'box';
}

# The width of a cell in characters (strings that are still raw UTF-8 bytes count as characters too).
sub _width {
  my $s = shift;
  utf8::decode($s) unless utf8::is_utf8($s);
  return length $s;
}

sub _cell { my $s = shift; $s = '' unless defined $s; $s =~ s/[\r\n\t]+/ /g; $s =~ s/^ +| +$//g; return $s }

# A cell as pieces that may start a new line: split at spaces and after commas ("64,65,66" -> "64," "65," "66").
# Each piece comes with the separator that followed it in the text (a space, or nothing after a comma).
sub _pieces {
  my $s = shift;
  my @p;
  while ($s =~ /\G([^\s,]*,|[^\s,]+)(\s*)/gc) { push @p, [ $1, $2 ne '' ? ' ' : '' ] }
  return @p;
}

# The lines a cell takes in a column $w characters wide.
sub _wrap {
  my ($s, $w) = @_;
  my ($line, $sep, @lines) = ('', '');
  for my $p (_pieces($s)) {
    my ($text, $next) = @$p;
    if ($line eq '')                                                { $line = $text }
    elsif (_width($line) + length($sep) + _width($text) <= $w)      { $line .= $sep . $text }
    else                                                            { push @lines, $line; $line = $text }
    $sep = $next;
  }
  push @lines, $line;
  return \@lines;
}

# The terminal's width in columns: $COLUMNS if it is a number, else what the terminal says, else 80.
sub terminal_width {
  return $ENV{COLUMNS} + 0 if ($ENV{COLUMNS} // '') =~ /^[1-9]\d*$/;
  for my $cmd ('stty size </dev/tty 2>/dev/null', 'tput cols 2>/dev/null') {
    my $out = `$cmd`;
    next unless defined $out;
    return $1 + 0 if $out =~ /(?:^|\s)([1-9]\d*)\s*$/;
  }
  return 80;
}

# render_box(\@header, \@rows, $max_width) -> the boxed table as text. With a $max_width long values are wrapped to fit it;
# dies with a one-line message if the table cannot fit even with everything wrapped. No $max_width: no wrapping.
sub render_box {
  my ($header, $rows, $max) = @_;
  my $n = @$header;
  my @all = map { [ map { _cell($_) } @$_ ] } $header, @$rows;     # the header first
  my @w     = (0) x $n;                                          # natural widths
  my @floor = (0) x $n;                                          # the narrowest a column can be: its longest piece
  for my $r (@all) {
    for my $i (0 .. $n - 1) {
      my $c = $r->[$i] // '';
      my $width = _width($c);
      $w[$i] = $width if $width > $w[$i];
      for my $p (_pieces($c)) { my $pw = _width($p->[0]); $floor[$i] = $pw if $pw > $floor[$i] }
    }
  }
  if (defined $max) {
    my $overhead = 3 * $n + 1;                                      # "| " between cells and " |" at the ends
    my ($need, $total) = ($overhead, $overhead);
    $need += $_ for @floor;
    $total += $_ for @w;
    die sprintf("the terminal is %d columns wide but this table needs at least %d\n", $max, $need) if $need > $max;
    while ($total > $max) {                                         # take a column from the widest one that can still shrink
      my $pick;
      for my $i (0 .. $n - 1) { $pick = $i if $w[$i] > $floor[$i] && (!defined $pick || $w[$i] > $w[$pick]) }
      $w[$pick]--; $total--;
    }
  }

  my $rule = '+' . join('+', map { '-' x ($_ + 2) } @w) . "+\n";
  my $head = shift @all;
  my @cooked = map { my $r = $_; [ map { _wrap($r->[$_] // '', $w[$_]) } 0 .. $n - 1 ] } $head, @all;
  my $wrapped = grep { my $r = $_; grep { @$_ > 1 } @$r } @cooked;  # any cell on more than one line?
  my $text = sub {
    my $r = shift;
    my $height = 1;
    for my $c (@$r) { $height = @$c if @$c > $height }
    my $out = '';
    for my $l (0 .. $height - 1) {
      $out .= '| ' . join(' | ', map { my $s = $r->[$_][$l] // ''; $s . (' ' x ($w[$_] - _width($s))) } 0 .. $n - 1) . " |\n";
    }
    return $out;
  };
  my $headrow = shift @cooked;
  return $rule . $text->($headrow) . $rule
       . join($wrapped ? $rule : '', map { $text->($_) } @cooked) . $rule;
}

sub _have_cmd {
  my $cmd = shift;
  my ($first) = $cmd =~ /^\s*(\S+)/ or return 0;
  return -x $first ? 1 : 0 if $first =~ m{/};
  for my $dir (split /:/, $ENV{PATH} // '') { return 1 if -x "$dir/$first" && !-d "$dir/$first" }
  return 0;
}

# The number of lines of the header block of a boxed table: the top rule, the field names (more than one line if they wrap)
# and the rule under them.
sub _header_lines {
  my $text = shift;
  my ($n, $rules) = (0, 0);
  for my $line (split /\n/, $text) { $n++; last if $line =~ /^\+/ && ++$rules == 2 }
  return $n;
}

# less 630 and newer can keep the first N lines on screen while scrolling (--header=N).
sub _less_can_lock_header {
  my $cmd = shift;
  my ($first) = $cmd =~ /^\s*(\S+)/ or return 0;
  my $v = `$first --version 2>/dev/null`;
  return (defined $v && $v =~ /^less (\d+)/ && $1 >= 630) ? 1 : 0;
}

# Print $text through the pager (a short text just appears, as less -F does), or straight out if there is no pager.
# $header_lines: how many lines at the top stay on screen while scrolling (only when the pager is plain less, 630 or newer).
sub page_text {
  my ($text, $header_lines) = @_;
  my $pager = $ENV{STRATA_PAGER} // $ENV{PAGER} // 'less';
  if ($pager =~ /^\s*(?:|off|none|cat)\s*$/i || !_have_cmd($pager)) { print $text; return }
  if ($header_lines && $pager =~ m{^\s*(?:\S*/)?less(?:\.exe)?(?:\s[^|;&<>]*)?$} && _less_can_lock_header($pager)) {
    $pager .= " --header=$header_lines";                            # the field names stay put while the rows scroll
  }
  local $ENV{LESS} = '-FRX' unless defined $ENV{LESS};              # quit if it fits the screen, keep what is shown on exit
  local $SIG{PIPE} = 'IGNORE';                                      # the reader quit early (q in less): not an error
  open(my $fh, '|-', $pager) or do { print $text; return };
  binmode($fh, ':utf8') if grep { $_ eq 'utf8' } PerlIO::get_layers(STDOUT);
  print {$fh} $text;
  close $fh;
  return;
}

# print_rows(header => [...], rows => [[...], ...], plain_header => "text", plain_row => sub { my ($row) = @_; "text" })
# The plain_* arguments say what to print when the output is not a terminal (default: the cells joined by one space).
sub print_rows {
  my %a = @_;
  my ($header, $rows) = ($a{header}, $a{rows});
  my $mode = table_mode();
  if ($mode eq 'plain') {
    my $line = $a{plain_row} // sub { join ' ', map { _cell($_) } @{ $_[0] } };
    print(($a{plain_header} // join(' ', @$header)), "\n");
    print $line->($_), "\n" for @$rows;
  } elsif ($mode eq 'box') {
    my $tty = -t STDOUT;
    # on a terminal: fit it; piped with an exported $COLUMNS: fit that; otherwise no limit
    my $width = $tty ? terminal_width() : (($ENV{COLUMNS} // '') =~ /^[1-9]\d*$/ ? $ENV{COLUMNS} + 0 : undef);
    my $text = eval { render_box($header, $rows, $width) };
    if (!defined $text) {
      my $why = $@; $why =~ s/\s+$//;
      (my $prog = $0) =~ s{.*/}{};
      print STDERR "$prog: $why (widen the terminal, or use STRATA_TABLE=plain)\n";
      exit 1;
    }
    $tty ? page_text($text, _header_lines($text)) : print $text;
  } else {
    Term::TablePrint::print_table([ $header, map { [ map { _cell($_) } @$_ ] } @$rows ]);
  }
  return;
}

1;
