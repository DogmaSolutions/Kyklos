#!/usr/bin/perl
# open-tasks.pl -- read a story's description on stdin and print its first open task that can still be worked, or
# nothing when it has none.
#
# A task section runs from a heading titled "Tasks", "Task list", "To do", "Work", "Remaining work", "Open work" or
# "<up to two words> tasks" to the next heading of the same or a higher level (the grammar the bridge's block verb uses
# when it marks the open tasks of a blocked story). An open task is a "[ ]" or "[~]" checkbox of a "-", "*", "+" or
# numbered bullet inside such a section. It can still be worked unless it ends with the wait the block verb appends,
# "(waits on <what>)". A done task ("[x]") and a blocked one ("[!]") are not open. Lines inside fenced code are never
# tasks.
#
# A closing task is an open task whose text starts with "proof", "close", "merge", "release" or "review" (any case): it
# ends the story and cannot be worked while the story waits on the owner, so it is never the answer; the story counts
# as workable only when some OTHER open task is not waiting.
#
# Output: the workable task's text (one line), or "UNRECOGNISED" when the description has no task section the grammar
# knows but has headings or checkboxes (its work sits under a heading this reader cannot tell is a task list, so
# nothing is judged), or nothing.
use strict;
use warnings;

no warnings 'utf8';
binmode STDIN, ':encoding(UTF-8)';
binmode STDOUT, ':encoding(UTF-8)';
local $/;
my $text = <STDIN>;
$text = '' unless defined $text;
$text =~ s/\r//g;

my $fenced = 0;
my $level = 0;
my $sectionSeen = 0;
my $structure = 0;
for my $line (split /\n/, $text, -1) {
    if ($line =~ /^\s*(```|~~~)/) { $fenced = !$fenced; next; }
    next if $fenced;
    $structure = 1 if $line =~ /^[ \t]*([-*+]|[0-9]+[.)])[ \t]+\[[ ~xX!]\]/;
    if ($line =~ /^[ \t]*(#{1,6})[ \t]+(\S.*)$/) {
        $structure = 1;
        my ($hashes, $title) = (length $1, lc $2);
        $level = 0 if $level > 0 && $hashes <= $level;
        if ($level == 0) {
            $title =~ s/[*_`]|<[^>]*>//g;
            $title =~ s/[ \t]*(\(|:| - | \x{2014} | \x{2013} ).*$//;
            $title =~ s/^[ \t.:!?]+|[ \t.:!?]+$//g;
            $title =~ s/[ \t]+/ /g;
            if ($title =~ /^(tasks?|task list|tasklist|todo|to do|to-do|([a-z0-9]+ ){1,2}tasks|(remaining |open )?work)$/) { $level = $hashes; $sectionSeen = 1; }
        }
        next;
    }
    next unless $level > 0;
    next unless $line =~ /^[ \t]*([-*+]|[0-9]+[.)])[ \t]+\[( |~)\]/;
    next if $line =~ /\(waits on [^()]*\)\s*$/;
    (my $task = $line) =~ s/^\s+|\s+$//g;
    (my $words = $task) =~ s/^([-*+]|[0-9]+[.)])[ \t]+\[[ ~]\][ \t]*//;
    $words =~ s/^[*_`\s]+//;
    next if $words =~ /^(proof|close|merge|release|review)\b/i;
    print substr($task, 0, 160), "\n";
    exit 0;
}
print "UNRECOGNISED\n" if !$sectionSeen && $structure;
exit 0;
