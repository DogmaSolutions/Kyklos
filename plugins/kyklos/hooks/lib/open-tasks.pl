#!/usr/bin/perl
# open-tasks.pl -- read a story's description on stdin and print its first open task that can still be worked, or
# nothing when it has none.
#
# A task section runs from a heading titled "Tasks", "Task list", "To do", "Work", "Remaining work", "Open work" or
# "<up to two words> tasks" to the next heading of the same or a higher level. The patterns are the ones the bridge's
# block verb marks the open tasks of a blocked story with, read from story-grammar.generated.sh beside this script; a
# missing or unreadable file stops the reader. An open task is a "[ ]" or "[~]" checkbox of a "-", "*", "+" or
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
use File::Basename qw(dirname);

no warnings 'utf8';
binmode STDIN, ':encoding(UTF-8)';
binmode STDOUT, ':encoding(UTF-8)';

# story_pattern <name> -> the pattern of that name, compiled.
my %patterns;
{
    my $file = dirname(__FILE__) . '/story-grammar.generated.sh';
    open(my $fh, '<:encoding(UTF-8)', $file) or die "open-tasks: the story grammar $file cannot be read\n";
    while (my $line = <$fh>) { $patterns{$1} = $2 if $line =~ /^(KYKLOS_RULE_[A-Z_]+)='([^']*)'\s*$/; }
    close($fh);
}
sub story_pattern {
    my ($name) = @_;
    die "open-tasks: the story grammar holds no $name\n" unless defined $patterns{$name};
    return qr/$patterns{$name}/;
}
my $HEADING = story_pattern('KYKLOS_RULE_HEADING');
my $TITLE_MARKUP = story_pattern('KYKLOS_RULE_TITLE_MARKUP');
my $TITLE_TAIL = story_pattern('KYKLOS_RULE_TITLE_TAIL');
my $TASK_TITLE = story_pattern('KYKLOS_RULE_TASK_TITLE');
my $OPEN_TASK = story_pattern('KYKLOS_RULE_OPEN_TASK');
my $ANY_TASK = story_pattern('KYKLOS_RULE_ANY_TASK');
my $WAITING_TASK = story_pattern('KYKLOS_RULE_WAITING_TASK');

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
    $structure = 1 if $line =~ $ANY_TASK;
    if ($line =~ $HEADING) {
        $structure = 1;
        my ($hashes, $title) = (length $1, lc $2);
        $level = 0 if $level > 0 && $hashes <= $level;
        if ($level == 0) {
            $title =~ s/$TITLE_MARKUP//g;
            $title =~ s/$TITLE_TAIL//;
            $title =~ s/^[ \t.:!?]+|[ \t.:!?]+$//g;
            $title =~ s/[ \t]+/ /g;
            if ($title =~ $TASK_TITLE) { $level = $hashes; $sectionSeen = 1; }
        }
        next;
    }
    next unless $level > 0;
    next unless $line =~ $OPEN_TASK;
    next if $line =~ $WAITING_TASK;
    (my $task = $line) =~ s/^\s+|\s+$//g;
    (my $words = $task) =~ s/$OPEN_TASK[ \t]*//;
    $words =~ s/^[*_`\s]+//;
    next if $words =~ /^(proof|close|merge|release|review)\b/i;
    print substr($task, 0, 160), "\n";
    exit 0;
}
print "UNRECOGNISED\n" if !$sectionSeen && $structure;
exit 0;
