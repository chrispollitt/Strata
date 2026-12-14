#!/usr/bin/perl

use Modern::Perl '2018';
use experimental 'signatures';
use Net::IMAP::Simple;
use Net::SMTP;
use Email::MIME;
use Data::Dumper;
use File::Slurp;
use strict;
use warnings; no warnings  'experimental';
binmode(STDOUT, ":utf8");

our $Host = 'gmail.com';
our $User = undef;
our $Pass = undef;

sub initg() {
  # the login and secret come from the vault (auth get: login, a tab, the secret; the secret never goes on a command line)
  my $got = '';
  if (open(my $fh, '-|', 'auth', 'get', 'imaps', $Host, '--with-login')) {
    local $/;
    $got = <$fh> // '';
    close($fh) or $got = '';
  }
  chomp $got;
  my ($u, $p) = split(/\t/, $got, 2);
  if (defined $p and length $u and length $p) {
    ($User, $Pass) = ($u, $p);
  } else {
    die "check_email.pl: auth has no imaps login for $Host (vault locked? ssh -t cpbee auth unlock)\n";
  }
}

# Save PDF attachments only if their name is what copy-minutes-to-website.sh picks up (VR0180-*inutes.pdf); --all-pdfs keeps every PDF.
our $All_pdfs   = grep { $_ eq '--all-pdfs' } @ARGV;
our $Minutes_re = qr/^VR0180-.*inutes\.pdf$/;

# An attachment name is the sender's text: keep only a plain file name (no directories, no odd characters), ending .pdf.
sub safe_name($name) {
  $name =~ s{^.*[/\\]}{};                       # basename, whichever slash it uses
  $name =~ s/[^\w .,()&+'-]/_/g;                # nothing but word characters, blanks and a few marks
  $name =~ s/^[.\s]+//;                         # no hidden or blank-led names
  $name = 'attachment.pdf' unless length $name;
  $name .= '.pdf' unless $name =~ /\.pdf$/i;
  return $name;
}

# Write to Downloads without overwriting an identical file and without leaving a half-written one for the next script to find.
sub save_pdf($name, $body) {
  my $dir = $ENV{HOME} . '/Downloads';
  -d $dir or die "check_email.pl: no such directory: $dir\n";
  my $dest = "$dir/" . safe_name($name);
  if (-e $dest and -s $dest == length($body) and read_file($dest, binmode => ':raw') eq $body) {
    print "Info: already have $dest\n";
    return;
  }
  write_file("$dest.part", { binmode => ':raw' }, $body);
  rename("$dest.part", $dest) or die "check_email.pl: cannot rename $dest.part: $!\n";
  print "Info: saved $dest\n";
}

sub check() {
  # Create the object
  my $imap = Net::IMAP::Simple->new(
    'imap.' . $Host,
    port    => 993,
    use_ssl => 1,
  ) ||  die "Unable to connect to IMAP: $Net::IMAP::Simple::errstr\n";
   
  # Log on
  if(!$imap->login($User, $Pass)) {
    print STDERR "IMAP login failed: " . $imap->errstr . "\n";
    exit(64);
  }
   
  # Print the subject's of all the messages in the INBOX
  my $nm = $imap->select('INBOX');
  defined $nm or die "Cannot select INBOX: " . $imap->errstr . "\n";
  print "Info: inbox listing:\n";
  for(my $i = 1; $i <= $nm; $i++) {
    my $star = " ";
    $star    = "*" unless($imap->seen($i));  # Unread      
    my $lines = $imap->get($i);
    if (!$lines) {
      print STDERR "Warning: cannot fetch message $i: " . $imap->errstr . "\n";
      next;
    }
    my $msg  = Email::MIME->new(join '', @$lines);
    print "--------------------------------------------\n";    
    printf("%s[%03d] %s %s\n", $star, $i, $msg->header('From') // '', $msg->header('Subject') // '');
#    print "--body 0:\n" . $msg->body . "\n" if(length $msg->body);
    $msg->walk_parts( sub {
      my ($part) = @_;
      return if $part->subparts; # multipart
      print "content_type: " . $part->content_type . "\n";
      my $name = $part->filename;
      return unless defined $name and $name =~ /\.pdf$/i;
      return unless $All_pdfs or safe_name($name) =~ $Minutes_re;
      my $body = $part->body;
      return unless defined $body and length $body;
      save_pdf($name, $body);
    });
  }
  
  # Logout
  $imap->quit;
}

sub sendmsg($to, $subject, $body) {
  # Create the object
  my $smtp = Net::SMTP->new(
    'smtp.' . $Host,
    Port    => 465,
    SSL     => 1,
  ) ||  die "Unable to connect to SMTP: $@\n";

  # Log on
  if(!$smtp->auth($User, $Pass)) {            # (authenticate)
    print STDERR "SMTP Login failed: " . $smtp->message() . "\n";
    exit(64);
  }
  
  # Send message
  $smtp->mail($User);                         # Create new message
  $smtp->to($to);                             # To
  $smtp->data();                              # .
  $smtp->datasend("To: $to\n");               # To
  $smtp->datasend("Subject: $subject\n");     # Subject
  $smtp->datasend("\n");                      # (end of headers)
  for my $line (split(/\n/, $body)) {         #   
    $smtp->datasend("$line\n");               # Body 
  }                                           #
  $smtp->dataend();                           # (end of body)
  print "Info: message sent\n";
  
  # Logout
  $smtp->quit;
}

sub main() {
  my $to      = 'someone@example.com';
  my $subject = 'Hello!';
  my $body    = <<"_EOF_";
Hello there,

How are you?

Take care.
_EOF_

  initg();
  check();
#  sendmsg($to, $subject, $body);
}

main();

__END__

------------------

Incoming Mail (IMAP) Server     : imap.gmail.com
Incoming Port                   : 993
Incoming Requires SSL           : Yes
Incoming Requires Authentication: Yes
Outgoing Mail (SMTP) Server     : smtp.gmail.com
Outgoing Port for SSL           : 465
Outgoing Port for TLS/STARTTLS  : 587
Outgoing Requires SSL           : Yes
Outgoing Requires TLS           : Yes (if available)
Outgoing Requires Authentication: Yes
Full Name                       : (your name)
Account Name                    : (your gmail address)
Password                        : (secret)

-------------

i Net-IMAP-Simple-1.2212-0/
i Email-Date-Format-1.005-0/
i Email-Simple-2.216-0/
i IO-Socket-SSL-2.072-0/
i libnet-3.13-0/
i Email-Address-XS-1.04-0/
i Text-Unidecode-1.30-0/
i Email-MIME-ContentType-1.026-0/
i Capture-Tiny-0.48-0/
i Email-MIME-Encodings-1.315-0/
i Email-MessageID-1.406-0/
i MIME-Types-2.21-0/
i Email-MIME-1.949-0/