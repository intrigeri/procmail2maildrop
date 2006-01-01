#! /usr/bin/perl -w

# Copyright (C) 2005 intrigeri@boum.org -- property is theft.
#
# This program is free software; you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation; either version 2 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.

# Description:
#   A ugly hack that outputs a stupid and basic conversion of a procmailrc
#   file to .mailfilter (maildrop config file) format.
#   Unrecognized patterns are commented out and kept.
#   procmail2maildrop works best with procmail directives like:
#   :0:
#   * ^X-Loop: debian-announce@lists.debian.org
#   .debian/

# Latest version can be checked-out from my SVN repository:
#   https://intrigeri.boum.org/svn/pub/procmail2maildrop

# Version:
#   $Id: procmail2maildrop.pl 3 2006-01-01 19:06:08Z intrigeri $

# Synopsys:
#   procmail2maildrop.pl <procmailrc filepath> [mailfilter filepath]
#   where:
#     - <procmailrc filepath> is the path to a .procmailrc file, which
#       won't be modified
#     - [mailfilter filepath] is the (optional) path to a filename were
#       to (over)write the output ; else, stdout will be used.

# Changelog
#    * 2006 01 01: added SVN version information and URL
#    * 2005 11 14: keep (recognized) rules order
#    * 2005 11 13: initial version

use strict;

# global switches
my $use_output_file = 0;

# global data holders
my @procmail_file;
my @rules; # use an 2-dim. array instead of a hash in order to preserve rules order
my $nr_rules = 0;
my @lost_n_found;
my %procmail_env;
my @maildrop_filters;
my @maildrop_env;

################################################################################
# functions
################################################################################

sub display_help
{
	print "Usage: procmail2maildrop.pl <procmailrc filepath> [mailfilter filepath]\n";
}

sub print_output
{
	if ($use_output_file)
	{
		print OUTPUT_FILE @_;
	}

	else
	{
		print @_;
	}
}

sub help_and_die
{
	my ($msg) = @_;

	display_help();
	print "\n";

	die $msg;
}

sub check_args {
	$ARGV[0] or help_and_die "fatal error: no procmailrc source filepath given !";

	if (($ARGV[0] eq "help") || ($ARGV[0] eq "-help") || 
	    ($ARGV[0] eq "--help") || ($ARGV[0] eq "-h"))
	{
		help_and_die "";
	}

	if ($ARGV[1])
	{
		open OUTPUT_FILE, ">$ARGV[1]" or die "fatal error: unable to open the given output filename !";
		$use_output_file = 1;
	}
}

sub add_to_rules {
  my $match = shift;
  my $dest = shift;
  $rules[0][$nr_rules] = $match;
  $rules[1][$nr_rules] = $dest;
  $nr_rules += 1;
}

sub add_to_lost_n_found {
  my $line = shift;
  ($line ne "") && push @lost_n_found, '#' . $line;
}

sub read_procmail_file {
	open PROCMAIL_FILE, $ARGV[0] or die "fatal error: unable to open the procmailrc file";
	@procmail_file = <PROCMAIL_FILE>;
	close PROCMAIL_FILE;
}

# parse_procmail_file:
#    - write recognized rules to @rules
#    - write variable declarations to %procmail_env
#    - write everything else to @lost_n_found
sub parse_procmail_file {
	my $line;
	my $match;
	my $dest;

	my $i = 0;
	while ($i<scalar(@procmail_file))
	  {
	    $line = $procmail_file[$i];
	    $line =~ s/^(.*)\n/$1/g; # remove newline
	    # ":0"-style line
	    if ($line =~ m/^:.*$/)
	      {
		# read two next lines
		$i = $i + 1;
		$match = $procmail_file[$i];
		$match =~ s/^(.*)\n/$1/g; # remove newline
		$i = $i + 1;
		$dest = $procmail_file[$i];
		$dest =~ s/^(.*)\n/$1/g; # remove newline
		# recognized pattern :
		# after the ":0"-style line, one line starting with '* ',
		# followed by one line looking like a mailbox name
		if ($match =~ m/\* .*/ && $dest =~ m,^[a-z0-9\.\$/-]+$,i)
		  {
		    $match =~ s/^\* (.*)/$1/;
		    add_to_rules($match,$dest);
		  }
		# unrecognized pattern
		else
		  {
		    add_to_lost_n_found($line);
		    add_to_lost_n_found($match);
		    add_to_lost_n_found($dest);
		  }
	      }
	    # variable declaration
	    elsif ($line =~ m/^[A-Z]+=.*$/)
	      {
		my $var_name=$line;
		$var_name =~ s/^([A-Z]+)=.*$/$1/;
		my $var_value=$line;
		$var_value =~ s/^[A-Z]+=(.*)$/$1/;
		$procmail_env{"$var_name"} = $var_value;
	      }
	    # neither ":0"-style line, nor variable declaration
	    else
	      {
		($line ne "") && add_to_lost_n_found($line);
	      }
	    $i = $i + 1;
	  }
      }

# If the given string contains '$MAILDIR', replace it by '$DEFAULT'.
# Else, prefix it with '$DEFAULT/'.
sub add_or_replace_DEFAULT {
  my $str = shift;
  if ( $str =~ m/\$MAILDIR/ )
    {
      $str =~ s/\$MAILDIR/\$DEFAULT/;
    }
  else
    {
      $str = '$DEFAULT/' . $str;
    }
  return $str;
}

# make_maildrop_filters:
#    - write all rules from @rules into @maildrop_filters, using maildrop syntax
sub make_maildrop_filters {
  my $match;
  my $dest;
  for (my $i=0; $i < $nr_rules; $i++)
    {
      $match = $rules[0][$i];
      $dest = $rules[1][$i];
      push @maildrop_filters, "if ( /$match/ )";
      push @maildrop_filters, "{";
      $dest = add_or_replace_DEFAULT($dest);
      push @maildrop_filters, "   to $dest";
      push @maildrop_filters, "}\n";
    }
}

sub add_to_maildrop_env {
  my $var_name = shift;
  my $var_value = shift;
  push @maildrop_env, "$var_name=$var_value";
}

# parse_procmail_env:
#    - convert some recognized procmail variables to maildrop variables (@maildrop_env)
#    - convert some recognized procmail variables to maildrop rules (@maildrop_filters)
#    - send everything else to @lost_n_found
sub parse_procmail_env {
  foreach my $var_name (keys(%procmail_env))
    {
      # treat recognized variables
      if ( $var_name eq "MAILDIR" )
	{
	  # convert procmail's $MAILDIR to maildrop's $DEFAULT
	  add_to_maildrop_env("DEFAULT",$procmail_env{$var_name});
	}
      elsif ( $var_name eq "DEFAULT" )
	{
	  # convert procmail's $DEFAULT to a filtering rule
	  push @maildrop_filters, "##### [converted from procmail's \$DEFAULT variable]";
	  push @maildrop_filters, "##### This has to be the last filtering rule.";
	  my $maildrop_to = add_or_replace_DEFAULT($procmail_env{$var_name});
	  push @maildrop_filters, "to $maildrop_to";
	}
      # send unrecognized variables to @lost_n_found
      else
	{
	  add_to_lost_n_found("$var_name=$procmail_env{$var_name}");
	}
    }
}

################################################################################
# main
################################################################################

check_args();

read_procmail_file();         # feed @procmail_file
parse_procmail_file();        # feed @rules, %procmail_env, and @lost_n_found
make_maildrop_filters();      # feed @maildrop_filters
parse_procmail_env();         # feed @maildrop_env, @maildrop_filters, and @lost_n_found

# output results
print_output "##### [converted]\n";
print_output "##### maildrop environment\n";
print_output join("\n", @maildrop_env);
print_output "\n\n";
print_output "##### [converted]\n";
print_output "##### maildrop filters\n";
print_output join("\n", @maildrop_filters);
print_output "\n\n";
print_output "##### [not converted]\n";
print_output "##### procmail2maildrop was not able to convert the following lines\n";
print_output "\n";
print_output join("\n", @lost_n_found);
print_output "\n";
