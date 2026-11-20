#!/usr/bin/env perl
# A harness's goto program, as `goto-instrument --show-goto-functions`
# dumps it, in a canonical form (verify/kani/kani.sh hashes it): two compilations of
# the same program give the same text, whatever else changed in the crate.
#
#   goto-instrument --show-goto-functions HARNESS.out | program.pl
#
# rustc numbers the crate's static allocations and Kani its globals across
# the whole crate (`AllocId(N, ...)`, `ceres_core::global::N`), so an edit
# anywhere renumbers them. They are renamed in the order they first appear
# in the functions' bodies, the functions taken in their names' order (which
# no number enters), `__CPROVER_initialize` left out of that count: it
# assigns every global its initial value, in the order of their numbered
# names, so its lines are sorted once renamed. The source locations (file,
# line, column) are dropped: they label the results, and do not change what
# CBMC checks; so are the instructions' numbers, which run on across the
# functions in their order (a jump names its target by a label of its
# function's).
#
# A function's mangled name (`_R...`, Rust's v0 mangling) numbers the impl
# it is in among its module's (`Xs<n>_`, `Ms<n>_`), the derived ones after
# those written, so a new impl renumbers the derives' after it. Each is
# replaced by its demangled name, which the dump gives in the function's
# header (`NAME /* MANGLED */`) and in which no such number enters: a trait
# has one impl for a type, a type one method of a name. A closure's type
# in it is named by its place in the source: its lines are dropped (a
# function instantiated with two closures of a file comes out the same
# twice, and keeps its mangled names). A demangled name two
# mangled ones share keeps them mangled. Two programs that come out the same
# here differ at most in those names, consistently renamed, and in their
# locations.
use strict;
use warnings;

my (@blocks, $block);
while (my $line = <STDIN>) {
    next if $line =~ /^Reading GOTO program/;
    if ($line =~ /^\^+$/) {
        $block = [];
        push @blocks, $block;
        next;
    }
    next unless $block;
    # The blank line before a function's header.
    next if $line =~ /^\s*$/;
    # A closure's type names it by where it is in the source
    # (`{closure@FILE:L:C: L:C}`): its file is kept, its lines dropped.
    $line =~ s#\{closure\@([^:}]+):\d+:\d+: \d+:\d+\}#{closure\@$1}#g;
    # An instruction's number and location: "// 12 file F line L column C
    # function G".
    next if $line =~ m{^\s*// \d+(?: .*)?$};
    push @$block, $line;
}

# The mangled names, demangled where the demangled name is one's alone.
my (%demangled, %uses);
for my $block (@blocks) {
    next unless @$block && $block->[0] =~ m{^(.*) /\* (_R\w+) \*/$};
    $demangled{$2} = $1;
    $uses{$1}++;
}
for my $block (@blocks) {
    for (@$block) {
        s{(_R\w+)}{ my $d = $demangled{$1}; defined $d && $uses{$d} == 1 ? $d : $1 }ge;
    }
}

my $name = qr/AllocId\(\d+, \w+\)|ceres_core::global::\d+/;
my (%canonical, $next);
$next = 0;
my $rename = sub {
    my ($text, $count) = @_;
    $text =~ s{($name)}{
        my $found = $1;
        my $kind = $found =~ /^AllocId/ ? 'alloc' : 'global';
        $canonical{$found} //= ($count ? "$kind#" . $next++ : "$kind?$found");
    }ge;
    return $text;
};

# First appearances: the functions in their names' order, but the initializer.
my @named = sort { $a->[0] cmp $b->[0] } grep { $_->[0] !~ /^__CPROVER_initialize / } @blocks;
for my $block (@named) {
    $rename->($_, 1) for @$block;
}
# What only the initializer names, in its sorted order.
for my $block (grep { $_->[0] =~ /^__CPROVER_initialize / } @blocks) {
    $rename->($_, 1) for sort @$block;
}

my @out;
for my $block (@blocks) {
    my @lines = map { $rename->($_, 0) } @$block;
    if ($block->[0] =~ /^__CPROVER_initialize /) {
        my $head = shift @lines;
        # The instruction numbers follow the order: drop them before sorting.
        @lines = ($head, sort map { (my $l = $_) =~ s{^\s*// \d+$}{}; $l } @lines);
    }
    push @out, join('', @lines);
}
print for sort @out;
