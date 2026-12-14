package Strata::Data;
# Checks on the spreadsheet data that the query scripts read (core Perl only).
use strict;
use warnings;
use Exporter 'import';
our @EXPORT_OK = qw(key_holder_warning is_inactive);

# The Key Log's Suite column holds a suite number or the name of whoever has the key (Garbage, Elevator, Telus ...).
# Text that starts with a digit is meant to be a suite: if it is not exactly one, a warning says what to tidy.
#   key_holder_warning($key, $holder, \%suites)   -> undef when fine, else the warning text
# %suites has the suites of the building as keys (the Suite column of Contacts & Roles.xlsx).
sub key_holder_warning {
  my ($key, $holder, $suites) = @_;
  $holder = '' unless defined $holder;
  $holder =~ s/^\s+|\s+$//g;
  return undef unless $holder =~ /^\d/;                       # a name, not a suite number: nothing to check
  return undef if $suites->{$holder};                         # exactly a suite
  my $three = substr($holder, 0, 3);
  return "key $key is assigned to '$holder', which is read as suite $three: tidy the Key Log"
    if $suites->{$three};                                     # 202? and the like
  return "key $key is assigned to '$holder', which is not a suite of this building: fix the Suite cell in the Key Log";
}

# The Active column of the Key Log: a row marked n (or no) is retired and left out; blank, a stray space or anything else is active.
sub is_inactive {
  my $v = shift;
  return 0 unless defined $v;
  return $v =~ /^\s*(?:n|no)\s*$/i ? 1 : 0;
}

1;
