#!/usr/bin/perl
#
# Look up a unit across the strata spreadsheets and the mesh (fob) database.
# Usage: unit-query.pl [FIELD VALUE]      FIELD: unit buzz owner phone renter rphone enterphone fob key laundry parking
#   unit, buzz        exact match (unit is case-insensitive)
#   owner, phone, renter, rphone, enterphone   case-insensitive regular expression
#   fob, key, laundry, parking                 the whole id, as written
# With no arguments every unit is listed.

use Modern::Perl '2018';
use experimental 'signatures';
use Excel2CSV;
use DBI;
use DBD::CSV;
use DBD::Pg;
use File::Copy;
use FindBin qw($RealBin);
use lib "$RealBin/lib";
use Strata::Table qw(print_rows);
use Strata::Data qw(key_holder_warning is_inactive);
use strict;
use warnings; no warnings  'experimental';
binmode(STDOUT, ":utf8");

# The mesh database login from the vault (the service record postgres mesh mesh, so no vault unlock).  The secret never
# goes on a command line.
sub mesh_login {
  if (open(my $fh, '-|', 'auth', 'get', 'postgres', 'mesh', 'mesh')) {
    my $p = <$fh>;
    close($fh);
    if ($? == 0 && defined $p) {
      chomp $p;
      return ('mesh', $p) if length $p;
    }
  }
  die "mesh_login: auth has no postgres record for mesh (is auth installed here?)\n";
}

# Trim a spreadsheet cell; blank cells come through as " ".
sub trim {
  my $s = shift // "";
  $s =~ s/^\s+|\s+$//g;
  return $s;
}

# A text field for the output line: trimmed, in double quotes.
sub quoted {
  my $s = trim(shift);
  $s =~ s/"/'/g;
  return qq/"$s"/;
}

# Unit names are the first three characters, upper case (101, BLD, GAR, VIS, a key holder's name...).
sub norm {
  return uc substr(trim(shift), 0, 3);
}

# Phone as NNN-NNN-NNNN (the sheet holds bare 10 digits, some older entries have dashes or parentheses).
sub fmt_phone {
  my $p = trim(shift);
  $p =~ s/\(//g; $p =~ s/\) ?/-/g;
  $p =~ s/^(\d{3})(\d{3})(\d{4})$/$1-$2-$3/;
  return $p || "000-000-0000";
}

our $Csv_ext   = '.csv';
our $Xls_ext   = '.xlsx';
our $Docs      = $ENV{HOME} . '/OneDrive/!Shared/Strata/docs';

# [csv base name, spreadsheet]
our @Sources = (
  [ owners  => "$Docs/Contacts & Roles$Xls_ext" ],
  [ keys    => "$Docs/Key Log$Xls_ext" ],
  [ lcards  => "$Docs/Laundry Card List by Unit$Xls_ext" ],
  [ parking => "$Docs/Parking$Xls_ext" ],
);

# Convert a spreadsheet to CSV (in the current directory) when there is no CSV yet or the spreadsheet is newer than our copy.
sub convert_if_stale($csv, $xls_file) {
  my $copy = $csv . $Xls_ext;
  return unless (! -f $copy) or (! -f $csv . "1" . $Csv_ext) or ((-M $xls_file) < (-M $copy));
  print "Converting $csv to CSV\n";
  copy($xls_file, $copy) or die "Cannot copy '$xls_file' to '$copy': $!\n";
  eval { excel2csv($csv); 1 } or do {
    my $err = $@ || 'unknown error';
    unlink $copy;                                  # so the next run converts again instead of trusting a bad CSV
    die "Cannot convert $csv to CSV: $err\n";
  };
}

# FIELD VALUE from the command line -> a test of one output row (a hash of the unquoted fields), or a usage error.
sub make_filter($field, $value) {
  my %exact = map { $_ => 1 } qw(unit buzz);
  my %regex = map { $_ => 1 } qw(owner phone renter rphone enterphone);
  my %id    = map { $_ => 1 } qw(fob key laundry parking);
  my %known = (%exact, %regex, %id);
  my $valid = join(', ', sort { $a cmp $b } keys %known);
  if (!defined $field || !exists $known{$field}) {
    print STDERR "Must use one of: $valid\n";
    exit 2;
  }
  if (!defined $value || !length $value) {
    print STDERR "Must supply value to match\n";
    exit 2;
  }
  if ($exact{$field}) {
    my $want = uc $value;
    return sub ($row) { uc($row->{$field}) eq $want };
  }
  if ($regex{$field}) {
    my $re = eval { qr/$value/i };
    if (!$re) {
      (my $why = $@) =~ s/ at \S+ line \d+.*//s;
      print STDERR "Bad pattern '$value': $why\n";
      exit 2;
    }
    return sub ($row) { $row->{$field} =~ $re };
  }
  my $re = qr/\b\Q$value\E\b/;          # ids are literal text (no regex), matched at word boundaries as before
  return sub ($row) { $row->{$field} =~ $re };
}

sub main(@argv) {
  # Check the arguments before anything slow or secret is touched
  my $filter = defined $argv[1] ? make_filter($argv[1], $argv[2]) : undef;

  # csv files
  chdir($ENV{HOME} . "/OneDrive/!Shared/Strata/docs/tmp") or die "Cannot chdir to the docs/tmp folder: $!\n";   # never write resident data into the current directory
  convert_if_stale(@$_) for @Sources;
  my ($csv1, $csv2, $csv3, $csv4) = map { $_->[0] } @Sources;

  # Connect to dbs
  my $dbh1 = DBI->connect(
    "dbi:CSV:", undef, undef, {
      f_dir      => ".",
      f_ext      => ".csv/r",
      RaiseError => 1,
    }
  ) or die "Cannot connect: $DBI::errstr";
  my $dbh2 = DBI->connect(
    "dbi:Pg:dbname=mesh;host=mesh", mesh_login(), {
      AutoCommit => 1,                              # read-only use: nothing to commit or roll back
      RaiseError => 1,
    }
  ) or die "Cannot connect: $DBI::errstr";

  # Do Queries
  my $owners = $dbh1->selectall_hashref("select * from ${csv1}1;", "suite");
  my $keyrows = $dbh1->selectall_hashref("select * from ${csv2}1;", "key");
  my $lcardrows = $dbh1->selectall_hashref("select * from ${csv3}1;", "unit");
  my $parkrows = $dbh1->selectall_arrayref("select * from ${csv4}1;", { Slice => {} });   # a unit (BLD) may have several rows
  my $userids   = $dbh2->selectall_hashref("
    select distinct users.userid,users.firstname,carddata.carddata
    from users,carddata
    where users.userid = carddata.userid;",
    "userid");
  my $fobids = $dbh2->selectall_hashref("
    select userid,carddata
    from carddata;",
    "carddata");

  # FOBS
  my %fobl;
  for my $fobid (sort {$a <=> $b} keys %$fobids) {
    my $ownerid = $$fobids{$fobid}{userid};
    my $user = $$userids{$ownerid};
    if (!$user || !length trim($$user{firstname})) {
      print STDERR "Warning: fob $fobid belongs to user $ownerid, who has no name in the users table\n";
      next;
    }
    my $name  = trim($$user{firstname});
    my $suite = norm($name);
    $$owners{$suite}{owner} = $name unless length trim($$owners{$suite}{owner});
    $fobl{$suite} .= "$fobid,";
  }
  # KEYS
  my %keyl;
  my %suites = map { $_ => 1 } grep { /^\d/ } keys %$owners;   # the suites of the building, before keys add any holders
  my @warnings;                                    # shown after the table, so a table viewer cannot hide them
  for my $keyid (sort {$a <=> $b} keys %$keyrows) {
    next if is_inactive($$keyrows{$keyid}{active});   # the Key Log's Active column: n = retired key, left out
    my $name = trim($$keyrows{$keyid}{suite});
    next unless length $name;                      # key not assigned (anywhere in the list, not only at its end)
    my $problem = key_holder_warning($keyid, $name, \%suites);
    push @warnings, $problem if defined $problem;
    my $suite = norm($name);
    $keyl{$suite} .= "$keyid,";
    $$owners{$suite}{owner} = $name unless length trim($$owners{$suite}{owner});
  }
  # Laundry CARDS
  my %lcardl;
  for my $unit (sort keys %$lcardrows) {
    my $row = $$lcardrows{$unit};                  # look up by the unit as written, then use its short name
    my $cards = join(",", map { trim($$row{$_}) } qw(card_1 card_2 card_3 card_4));
    $cards =~ s/,+$//;
    $lcardl{norm($unit)} = $cards;
  }
  # Parking spots (a unit can have several rows: BLD has the building's spots)
  my %parkl;
  for my $r (@$parkrows) {
    my %row = map { lc($_) => $$r{$_} } keys %$r;
    my $unit = trim($row{unit});
    next unless length $unit;
    my $suite = norm($unit);
    my $spots = join(",", grep { length } map { trim($row{$_}) } qw(assignment rental));
    $parkl{$suite} = join(",", grep { length } ($parkl{$suite} // "", $spots));
    $$owners{$suite}{owner} = "Building" if $suite eq "BLD";
  }

  # Print output
  my @rows;
  my %all_suites = map { $_ => 1 } (keys %fobl, keys %keyl, keys %lcardl, keys %parkl);
  for my $suite (sort {$a cmp $b} keys %all_suites) {
    my $o = $$owners{$suite} // {};
    my %row = (
      unit       => $suite,
      buzz       => trim($$o{buzzer}) || "000",
      owner      => trim($$o{owner}),
      phone      => fmt_phone($$o{owner_phone}),
      renter     => trim($$o{renter}),
      rphone     => fmt_phone($$o{renter_phone}),
      enterphone => trim($$o{enterphone_display}),
      fob        => ($fobl{$suite}   // "") =~ s/,$//r || "(none)",
      key        => ($keyl{$suite}   // "") =~ s/,$//r || "(none)",
      laundry    => ($lcardl{$suite} // "") =~ s/,$//r || "(none)",
      parking    => ($parkl{$suite}  // "") =~ s/,$//r || "(none)",
    );
    next if $filter && !$filter->(\%row);
    push @rows, [ @row{qw(unit buzz owner phone renter rphone enterphone fob key laundry parking)} ];
  }

  # On a terminal: a table (see Strata::Table); piped: the plain text, with the names in quotes so they stay one field.
  print_rows(
    header       => [qw(Unit Buzz Owner Phone Renter RPhone Enterphone Fobs Keys LCards Parking)],
    rows         => \@rows,
    plain_header => "UNI BUZ OWNER PHONE RENTER RPHONE ENTERPHONE FOBS KEYS LCARDS PARK",
    plain_row    => sub {
      my @c = @{ $_[0] };
      join(" ", $c[0], $c[1], quoted($c[2]), $c[3], quoted($c[4]), $c[5], quoted($c[6]), @c[7 .. 10]);
    },
  );
  print STDERR "Warning: $_\n" for @warnings;

  # Disconnect
  $dbh1->disconnect();
  $dbh2->disconnect();
}

# call main
main($0, @ARGV);

__END__

Suite,Owner,Renter,Enterphone_Display,Buzzer,Owner_Phone,Renter_Phone,Parking_Stall,Owner_Email,Facebook,Year,NOTES

F 'suite'              => 308
* 'owner'              => 'First Last'
* 'renter'             => ''
* 'enterphone_display' => 'Lastname'
* 'buzzer'             => 905
* 'owner_phone'        => '6041234567'   (bare digits; formatted to 604-123-4567 on output)
* 'renter_phone'       => ''
  'parking_stall'      => 24
  'owner_email'        => 'firstlast@gmail.com'
  'facebook'           => 'firstlast'
  'year'               => 2017
  'notes'              => ''
(* = printed by this script)

Key Log.xlsx, Sheet1:  Key, Suite (a suite or a holder such as Garbage), Date, Notes, Active (n = retired key: left out)
