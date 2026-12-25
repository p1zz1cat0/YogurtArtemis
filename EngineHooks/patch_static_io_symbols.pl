#!/usr/bin/perl
use strict;
use warnings;
use FindBin qw($Bin);

open my $table, '<', "$Bin/intercepted_symbols.txt" or die "open symbol table: $!\n";
my @symbols;
my %seen;
while (my $line = <$table>) {
    $line =~ s/#.*//;
    next unless $line =~ /\S/;
    my @fields = split ' ', $line;
    die "invalid symbol table row: $line" unless @fields == 2 || @fields == 3;
    my ($source, $replacement, $definition) = @fields;
    die "symbol lengths differ: $source -> $replacement\n"
        unless length($source) == length($replacement);
    die "duplicate symbol: $source\n" if $seen{$source}++;
    push @symbols, [$source, $replacement, $definition // $replacement];
}
close $table;
die "empty symbol table\n" unless @symbols;

if (@ARGV && $ARGV[0] eq '--check') {
    shift @ARGV;
    my $nm = shift @ARGV;
    die "usage: patch_static_io_symbols.pl --check nm object...\n" unless $nm && @ARGV;
    open my $definitions, '-|', $nm, '-gjU', @ARGV or die "run nm: $!\n";
    my %defined;
    while (my $line = <$definitions>) {
        chomp $line;
        $defined{$line} = 1;
    }
    close $definitions or die "nm failed\n";
    for my $symbol (@symbols) {
        die "missing host interception definition: $symbol->[2]\n"
            unless $defined{$symbol->[2]};
    }
    exit 0;
}

my ($source, $destination) = @ARGV;
die "usage: patch_static_io_symbols.pl source.a destination.a\n"
    unless @ARGV == 2;
open my $input, '<:raw', $source or die "open $source: $!\n";
my $archive = do { local $/; <$input> };
close $input;
for my $symbol (@symbols) {
    my ($from, $to) = map { "$_\0" } @$symbol[0, 1];
    my $count = ($archive =~ s/\Q$from\E/$to/g);
    die "symbol $symbol->[0] was not present in $source\n" unless $count;
}
open my $output, '>:raw', $destination or die "open $destination: $!\n";
print {$output} $archive;
close $output or die "write $destination: $!\n";
