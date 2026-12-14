package Strata::Table;
# Print a table the way the terminal can best show it (core Perl only, so the helper itself needs no installs):
#   * on a terminal with Term::TablePrint installed: its interactive viewer, as /usr/local/bin/csvsql does (arrow keys, q to leave)
#   * on a terminal without it: a boxed ASCII table
#   * not on a terminal (a pipe or a file): the plain text the script has always printed, so grep and friends keep working
# STRATA_TABLE=plain|box|pager|auto overrides the choice (auto is the default).
use strict;
use warnings;
use Exporter 'import';
our @EXPORT_OK = qw(print_rows table_mode);

# 'plain', 'box' or 'pager'
sub table_mode {
  my $want = lc($ENV{STRATA_TABLE} // 'auto');
  die "STRATA_TABLE must be auto, pager, box or plain (not '$want')\n" unless $want =~ /^(?:auto|pager|box|plain)$/;
  return $want if $want eq 'plain' || $want eq 'box';
  if ($want eq 'auto') {
    return 'plain' unless -t STDOUT;
    return _have_pager() ? 'pager' : 'box';
  }
  return 'pager' if _have_pager();
  warn "Term::TablePrint is not installed; showing a box table instead\n";
  return 'box';
}

sub _have_pager { return eval { require Term::TablePrint; 1 } ? 1 : 0 }

# The width of a cell in characters (strings that are still raw UTF-8 bytes count as characters too).
sub _width {
  my $s = shift;
  utf8::decode($s) unless utf8::is_utf8($s);
  return length $s;
}

sub _cell { my $s = shift; $s = '' unless defined $s; $s =~ s/[\r\n\t]+/ /g; return $s }

sub _box {
  my ($header, $rows) = @_;
  my @all = map { [ map { _cell($_) } @$_ ] } $header, @$rows;
  my @w = (0) x @$header;
  for my $r (@all) { for my $i (0 .. $#w) { my $n = _width($r->[$i] // ''); $w[$i] = $n if $n > $w[$i] } }
  my $line = '+' . join('+', map { '-' x ($_ + 2) } @w) . "+\n";
  my $fmt = sub {
    my $r = shift;
    return '| ' . join(' | ', map { my $c = $r->[$_] // ''; $c . (' ' x ($w[$_] - _width($c))) } 0 .. $#w) . " |\n";
  };
  my $head = shift @all;
  return $line . $fmt->($head) . $line . join('', map { $fmt->($_) } @all) . $line;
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
    print _box($header, $rows);
  } else {
    Term::TablePrint::print_table([ $header, map { [ map { _cell($_) } @$_ ] } @$rows ]);
  }
  return;
}

1;
