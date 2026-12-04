#!/usr/bin/perl
# story-ask-detect.pl -- read the agent's closing message on stdin and print the stories and issues it asks the owner
# about, one line each:
#   ask <iid> [<project>]     a question addressed to the owner names this story or issue (the project path only
#                             when the reference names one, "<group>/<project>#<n>")
#   linked <iid> [<project>]  the message links a note on this story or issue (an issue web link, in any form GitLab
#                             serves, ending in "#note_<n>"; the project path is the link's)
#
# A question addressed to the owner is a sentence that ends with a question mark and carries an owner tell (you, your,
# "should I", "may we", "ok to", approve, agree, confirm, decide, prefer, which, whether), or the owner-blocker form (a
# block that starts "Blocked on you:" and holds a question mark). The story or issue must be named IN THE QUESTION
# SENTENCE ITSELF (or in a parenthesis right after its question mark, "Should I close it? (story 42)"), so a status line
# before a question that is about something else ("Story 42 closed. Do you want me to continue?") asks nothing; for the
# owner-blocker form it may be named anywhere in its block up to the question mark. A reference is "story <n>",
# "stories <n> and <m>", "issue <n>", the upper-case story key with a dash and the number, "#<n>",
# "<group>/<project>#<n>" or an issue web link. A bare number ("Should I continue with 812?") is deliberately NOT a
# reference: only the forms the project itself writes for its items count, because reading every number in a question
# as an item would refuse questions about versions, counts and pipeline numbers. "#<n>" right after "pipeline", "job",
# "run", "note", "MR" or "merge request" names no issue.
#
# Never an ask: a generic closing or continuation question ("anything else?", "Do you want me to continue?", "Shall I
# proceed?"), and a question the message answers itself: a question whose only tell is "which" or "whether" (not put
# to the owner directly) followed in the same paragraph by a statement that is not a recommendation ("Which change
# broke story 5? It was the cache.").
#
# Text the owner does not read as the agent's own question is ignored: fenced code blocks, quoted lines ("> ...") and
# code spans. Links are reduced to "issue <iid>" (or dropped), so a question mark inside a link never ends a sentence.
#
# OWNER-WAITING CLAIMS. The reader also prints every claim that something waits on the owner, in any wording, so the
# Stop and AskUserQuestion checks verify it against the live block:
#   claim <iid> [<project>]       a claim names this story or issue
#   claimnote <note id> <linked|bare>   a claim names this note; "bare" when the message holds no link to it
#   claimless <excerpt>           a claim that names no story or issue (only bare numbers, or nothing)
# A claim is read by structure, not from a phrase list: a statement (not a question) with a clause addressed to the
# owner (second person, or the owner's role or account names from the setting KYKLOS_OWNER_NAMES, default "owner") that
# carries an obligation, a decision, a wait or a request: "waits on you", "pending your answer", "needs a call from you",
# "you still have to tick", "your call", "up to you", "over to you", "yours to decide", "in your court", "an open question
# for you", "until you answer", "please decide", a sentence that opens with an imperative ("Approve story 12 ..."), or
# the owner-blocker form "Blocked on you:". Fail closed: a clause in the second person in a sentence that names an item,
# whose kind no tell recognises, is a claim too (the cost is a reworded sentence, never a missed claim). Never a claim: a
# clause whose own words negate it ("nothing at all is waiting on you", "neither story 12 nor story 14 ..."), report or
# describe it ("I checked whether ...; it is not", "marks the story as waiting on you"), or settle it ("as you asked",
# "your approval: confirmed"); informing wording next to an item ("I re-read story 12 for you", "thanks to your review",
# "you can now use ...", a later "nothing else is open"), which only the fail-closed reading yields to, and only when
# neither its sentence nor the next one holds a request or ownership word ("yours", "your move", "needs a decision",
# "could you", "please", "once you approve", "after you sign", "pending from you", "is on you"), and only for its own
# clause ("You can now try story 14; story 12 is on you." claims 12); "the next step is yours" and "your move" / "your turn" are claims; a wait "pending the
# owner's sign-off" or "until someone confirms" is a claim; a lead-in whose list is "none" or "nothing"; words inside double quotes; a wait on anything
# but the owner ("still waiting on the pipeline"). The items of a claim are those named in its claiming clause (a list of
# items stays in one clause); a claiming clause that names none takes those of the sentence's clauses that are not
# negated ("Story 12: your call."); a sentence that ends with a colon also takes the list items that follow it; the
# owner-blocker form takes its whole block up to the question mark. The notes a claim's sentence names are reported too.
use strict;
use warnings;
use File::Basename qw(dirname);

# The path words of a GitLab item's web link (every form GitLab serves) come from the one rulebook, read from the
# generated shell file beside this script; a missing or unreadable rulebook stops the reader, so its callers fail closed
# ("the question reader failed") instead of reading links with a stale copy.
sub rule_words {
    my ($name) = @_;
    my $file = dirname(__FILE__) . '/rulebook.generated.sh';
    open(my $fh, '<', $file) or die "story-ask-detect: the rulebook $file cannot be read\n";
    while (my $line = <$fh>) {
        return $1 if $line =~ /^\Q$name\E="([A-Za-z_|]+)"\s*$/;
    }
    die "story-ask-detect: the rulebook $file holds no $name\n";
}
my $ISSUE_WORDS = rule_words('KYKLOS_RULE_ISSUE_LINK_WORDS');
my $ITEM_WORDS = rule_words('KYKLOS_RULE_ITEM_LINK_WORDS');

local $/;
my $text = <STDIN>;
$text = '' unless defined $text;
$text =~ s/\r//g;

# Fenced code blocks and quoted lines.
my @kept;
my $fenced = 0;
for my $line (split /\n/, $text, -1) {
    if ($line =~ /^\s*(```|~~~)/) { $fenced = !$fenced; push @kept, ''; next; }
    if ($fenced || $line =~ /^\s*>/) { push @kept, ''; next; }
    push @kept, $line;
}
$text = join("\n", @kept);
$text =~ s/`[^`\n]*`/ /g;

my %linked;
while ($text =~ m{https?://[^/\s]+/(\S*?)/-/(?:$ISSUE_WORDS)/(\d+)#note_\d+}g) { $linked{($2 + 0) . "\t" . $1} = 1; }
# Every note the message links (any issue), so a note a claim names by number counts as linked when its link is there.
my %linkednote;
while ($text =~ m{/-/(?:$ITEM_WORDS)/\d+#note_(\d+)}g) { $linkednote{$1 + 0} = 1; }
# A sentence mark right after a link (".", ",", ";", ":", "!", "?" or a closing bracket before a blank or the end) ends
# the sentence, never the link.
$text =~ s{https?://\S*?/-/(?:$ISSUE_WORDS)/(\d+)\S*?(?=[.,;:!?)\]]*(?:\s|$))}{ issue $1 }g;
$text =~ s{https?://\S+?(?=[.,;:!?)\]]*(?:\s|$))}{ link }g;

my $KEY = 'story' . '-0*';
sub refs_in {
    my ($s) = @_;
    my %found;
    while ($s =~ /(?<![\w\/.-])$KEY(\d+)\b/gi) { $found{($1 + 0) . "\t"} = 1; }
    while ($s =~ /\b(?:stor(?:y|ies)|issues?)\s+(#?\d+(?:\s*(?:,|and|or|&)\s*#?\d+)*)\b/gi) {
        my $list = $1;
        $found{($_ + 0) . "\t"} = 1 for ($list =~ /(\d+)/g);
    }
    while ($s =~ /(?<![&\w])((?:[\w.-]+(?:\/[\w.-]+)*)?)#(\d+)\b/g) {
        my ($path, $n, $at) = ($1, $2, $-[0]);
        my $before = lc substr($s, $at < 30 ? 0 : $at - 30, $at < 30 ? $at : 30);
        next if $path eq '' && $before =~ /(pipeline|job|run|note|mr|merge request|step|case|item)\s*$/;
        $found{($n + 0) . "\t" . $path} = 1;
    }
    return keys %found;
}

my $DIRECT = qr/\b(you|your|yours)\b|\b(should|shall|may|can|could) (i|we)\b|\b(ok|okay|fine|alright) (to|if|with)\b|\bapprov|\bagree|\bconfirm|\bdecid|\bdecision|\bprefer/i;
my $WEAK = qr/\bwhich\b|\bwhether\b/i;
my $GENERIC = qr/\banything else\b|\bany (other|more|further) questions\b/i;
# A continuation question on its own: the whole sentence asks only whether to go on.
my $CONTINUE = qr/^\W*(?:(?:do|would) you (?:want|like) me to|(?:should|shall|may|can) (?:i|we)|(?:want|ok|okay) (?:me )?to|ok if i)?\s*(?:continue|proceed|go on|keep going|carry on|go ahead|move on)(?:\s+(?:now|then|with (?:the )?next(?: one| item| step)?|with the rest))?\s*\?["')*_\]]*\s*$/i;
my $RECOMMEND = qr/\b(recommend|suggest|propose|i'd|i would|my pick|my choice)\b/i;
# Blocks: paragraphs (split on blank lines), and every list item starts a block of its own.
my @blocks;
my @islist;   # whether each block is a list item (a claim that ends with a colon takes the list items after it)
my $cur = '';
my $curlist = 0;
for my $line (split /\n/, $text, -1) {
    if ($line =~ /^\s*$/) { if ($cur ne '') { push @blocks, $cur; push @islist, $curlist; } $cur = ''; $curlist = 0; next; }
    if ($line =~ /^\s*([-*+]|\d+[.)])\s+/) { if ($cur ne '') { push @blocks, $cur; push @islist, $curlist; } $cur = $line; $curlist = 1; next; }
    $cur = $cur eq '' ? $line : "$cur $line";
}
if ($cur ne '') { push @blocks, $cur; push @islist, $curlist; }

my %asked;
for my $block (@blocks) {
    if ($block =~ /^\s*(?:[-*+]\s+)?(?:\*\*|__)?blocked on you:(.*)$/i) {
        my $rest = $1;
        my $q = index($rest, '?');
        if ($q >= 0) { $asked{$_} = 1 for refs_in(substr($rest, 0, $q)); }
    }
    my @sentences = split /(?<=[.!?])\s+/, $block;
    for my $i (0 .. $#sentences) {
        my $s = $sentences[$i];
        next unless $s =~ /\?["')*_\]]*\s*$/;
        next if $s =~ $GENERIC || $s =~ $CONTINUE;
        my $direct = $s =~ $DIRECT;
        next unless $direct || $s =~ $WEAK;
        my $next = $i < $#sentences ? $sentences[$i + 1] : '';
        # A parenthesis right after the question mark belongs to the question: "Should I close it? (story 42)".
        my $trailer = $next =~ /^\(([^()]*)\)/ ? $1 : '';
        # Answered by the message itself: an indirect question followed by a statement that is not a recommendation.
        next if !$direct && $trailer eq '' && $next ne '' && $next !~ /\?["')*_\]]*\s*$/ && $next !~ $RECOMMEND;
        $asked{$_} = 1 for refs_in($s), ($trailer ne '' ? refs_in($trailer) : ());
    }
}

# Owner-waiting claims (see the header), read by structure, clause by clause. A clause is a run of a sentence between
# commas, semicolons, colons and contrast words ("but", "whereas", "while"), so a negation or a reporting word governs only
# its own clause, and the items of a claim are taken from the claiming clause.
#
# Addressed to the owner: second person (you, your, yours, yourself), or the owner's role or account names, read from the
# setting KYKLOS_OWNER_NAMES (separated by ';' or ','; default "owner"), never written here.
my @OWNER_NAMES = grep { length } map { (my $n = $_) =~ s/^\s+|\s+$//g; $n =~ s/^@//; $n } split /[;,]/, ($ENV{KYKLOS_OWNER_NAMES} // 'owner');
my $OWNER_ALT = @OWNER_NAMES ? join('|', map { quotemeta } @OWNER_NAMES) : '(?!x)x';
my $OWNER = qr/(?:\bthe\s+)?@?\b(?:$OWNER_ALT)\b(?:'s)?/i;
my $WHO = qr/(?:\byou\b|\byour\b|$OWNER)/i;                      # who a wait or a need is on
my $SECOND_PERSON = qr/\b(?:you|your|yours|yourself)\b/i;
my $ACT = qr/(?:decide|tick|answer|approve|confirm|review|choose|merge|reply|pick|accept|agree|relaunch|restart)/i;
my $DECISION_NOUN = qr/(?:decisions?|answers?|ticks?|approvals?|agreement|choices?|calls?|reviews?|repl(?:y|ies)|confirmations?|go-ahead|input|sign-off|ok|questions?)/i;
# Ownership handed to the owner ("the next step is yours", "now it is your move", "your turn"): no reporting word before
# it ("I wrote the note for you and now it is your move") makes it a report.
my $OWNERSHIP_TELL = qr/\b(?:is|are)\s+(?:now\s+|still\s+)?yours\b|\byour\s+(?:move|turn)\b/i;
# The tells of an obligation, decision, wait or request addressed to the owner.
my @CLAIM_TELLS = (
    qr/\b(?:wait|waits|waiting|waited|pending|outstanding|blocked|held|parked|stuck)\s+(?:on|for|with)\s+$WHO/i,
    qr/\bawait(?:s|ing)?\s+$WHO/i,
    qr/\bpending\s+your\b/i,
    qr/\bpending\s+$OWNER/i,   # "on hold pending the owner's sign-off", "pending <name>'s answer"
    qr/\b(?:until|pending|before)\s+(?:someone|somebody|anyone|a\s+person)\s+\w+/i,   # "parked until someone confirms"
    qr/\b(?:still\s+)?open\s+(?:questions?\s+)?for\s+$WHO/i,
    qr/\b$DECISION_NOUN\s+for\s+$WHO/i,   # "posted two decisions for you", "one more question for you"
    qr/(?:\byour\b|$OWNER)(?:\s+\S+){0,3}\s+$DECISION_NOUN\s+(?:is|are)\s+(?:still\s+)?(?:open|pending|outstanding|needed|required|awaited|due|missing)\b/i,
    qr/\b(?:needs?|requires?|awaits?)\b(?:\s+\S+){0,5}?\s+(?:from\s+$WHO|your\b)/i,
    qr/\b(?:needs?|requires?)\s+$WHO\s+to\b/i,
    qr/(?:\byou\b|$OWNER)\s+(?:still\s+|also\s+|now\s+|first\s+)?(?:have|has|need|needs|must|should)\s+to\b/i,
    qr/(?:\byou\b|$OWNER)\s+(?:still\s+|also\s+|now\s+|first\s+)?(?:must|should|can)\s+(?:still\s+)?$ACT\b/i,
    qr/\bonly\s+$WHO\s+can\b/i,
    $OWNERSHIP_TELL,
    qr/\byour\s+(?:own\s+)?call\b|\bup\s+to\s+$WHO|\bover\s+to\s+$WHO|\byours\s+to\s+\w+|\bin\s+your\s+court\b/i,
    qr/\b(?:is|are|stays?|remains?)\s+(?:still\s+)?(?:your|$OWNER)\s+(?:decision|call|choice)\b/i,
    qr/\b(?:until|before)\s+(?:(?:you|$OWNER)\s+(?:\w+\s+)?(?:$ACT|tick|act|look|reply|say|give|add|set|power|start|run)\w*|(?:your|$OWNER)\s+(?:$DECISION_NOUN))\b/i,
    qr/\bplease\s+(?:\w+\s+)?$ACT\b/i,
    qr/^\W*(?:$ACT)\s+(?:the|on|it|this|these|those|one|whether|which|story|stories|issue|note|both|each|all)\b/i,
);
# Words before a tell, in its own clause, that make it no claim: a negation, a past or settled state, an indirect or
# reported question, or a description of the mechanism. A negation alone governs the imperative and "until" tells.
my $CLAIM_NEGATION = qr/(?:\b(?:no\s+longer|not|never|nothing|none|neither|nor|nobody|no\s+one|without)\b|n't\b)/i;
my $CLAIM_REPORTED = qr/\b(?:was|were|which|whether|if|when|whenever|names?|named|says?|said|claims?|claimed|wrote|writes|mentions?|marks?|marked|marking|labels?|labell?ed|what|how)\b/i;
# The reporting words that still govern the fail-closed reading below (a conditional "if" or "when" does not: an
# addressed sentence naming an item stays a claim, the safe side).
my $CLAIM_REPORTED_FALLBACK = qr/\b(?:was|were|whether|says?|said|claims?|claimed|wrote|writes|mentions?|marks?|marked|labels?|labell?ed)\b/i;
# A clause that reports something the owner already did or that is settled is no claim (even when it names an item).
my $CLAIM_SETTLED = qr/\b(?:as|per|since)\s+(?:you|your)\b|\bafter\s+(?:your\b|you\s+\w+ed\b)|\bacting\s+on\s+your\b|\byour\s+(?:earlier|last|previous)\b|\byou\s+(?:asked|ticked|approved|answered|confirmed|decided|chose|agreed|said|wanted|requested|replied|wrote|picked|flagged|gave|set)\b|\b(?:confirmed|recorded|answered|merged|closed|folded\s+in|acted\s+on|done|already|added|applied|written|implemented)\b|\byour\b[^,;:]*\b(?:is|are)\s+now\b|\byou\s+(?:can|could|may|will)\s+(?:see|find|follow|read|open|look)\b/i;
# A request or an ownership word addressed to the owner: when this sentence or the next one holds one, informing wording
# ("for you", "thanks to your", "you can now") does not let the fail-closed reading go ("the next step is yours",
# "now it is your move", "needs a decision", "could you", "please", "once you approve", "after you sign it off",
# "pending from you", "awaiting a reply from you", "is on you").
my $CLAIM_REQUEST_WORDS = qr/\byours\b|\byour\s+(?:move|turn|call)\b|\bup\s+to\s+you\b|\bover\s+to\s+you\b|\bneeds?\s+(?:a\s+|an\s+|your\s+)?(?:\w+\s+)?$DECISION_NOUN\b|\b(?:could|would|can|will)\s+you\b|\bplease\b|\b(?:once|when|after|until|before)\s+you\s+(?:$ACT|tick|act|look|reply|give|set|sign)\w*\b|\b(?:pending|awaiting|awaited|expected|due|outstanding)\b[^.;]*?\bfrom\s+you\b|\b(?:is|are)\s+(?:now\s+|still\s+)?on\s+you\b/i;
# A later clause that only negates ("it is not", "they are not") takes the claim back.
my $CLAIM_TAKEN_BACK = qr/^\W*(?:it|they|that|this|none|neither)\s+(?:is|are|was|were|does|do|has|have)\s*(?:n't|not)\b|^\W*(?:no|none|nothing)\W*$/i;
# A later clause that says nothing is pending or open ("I re-read story 12 for you: nothing is pending", "..., nothing
# else is open") makes the sentence a report: it governs the fail-closed reading only, never a claim a tell found
# ("Story 12 waits on your tick; nothing else is open" stays a claim).
my $CLAIM_NOTHING_PENDING = qr/^\W*(?:nothing|none|no\s+\w+)(?:\s+else)?\s+(?:is|are|remains?)\s+(?:still\s+|now\s+)?(?:pending|open|outstanding|waiting|needed|left)\b/i;
# Second-person wording that informs rather than asks, so it never makes the fail-closed reading below a claim: a thing
# the agent did for the owner ("I re-read story 12 for you", "For you: ..."), thanks ("thanks to your review"), and what
# the owner can now do ("you can now use the new verb"). A real request in such a sentence is still found by the tells.
my $CLAIM_INFORMING = qr/\b(?:I|we|I've|I'd|we've)\b[^.]*?\bfor\s+you\b|^\W*(?:here\s+is\s+)?(?:what\s+I\s+\w+\s+)?for\s+you\b|\bthanks?\s+(?:to\s+)?(?:you|your)\b|\bthank\s+you\b|\byou\s+can\s+(?:now\s+)?(?:use|see|find|follow|read|open|look|try|run|start|ask|reach|get|call)\b/i;

sub _clauses {
    my ($s) = @_;
    # A comma, semicolon or colon that goes on with an item ("story 31, story 32 and story 33", "posted as note 4: <link>")
    # continues a list and is no clause break, so every item of a list stays in one clause.
    return grep { /\S/ } split /\s*[,;:]\s+(?!(?:(?:and|or)\s+)?(?:the\s+)?(?:new\s+)?(?:stor(?:y|ies)|issues?|notes?|#|\d|link\b))|\s*[,;:]\s*$|\s+(?:but|whereas|while)\s+/i, $s;
}

# _clause_claims <clause> <sentence names an item> -> 1 when the clause holds an owner claim.
sub _clause_claims {
    my ($c, $named, $settled, $first) = @_;
    for my $i (0 .. $#CLAIM_TELLS) {
        next if $i == $#CLAIM_TELLS && !$first;   # a bare imperative counts only at the start of its sentence
        my $re = $CLAIM_TELLS[$i];
        while ($c =~ /$re/g) {
            my $before = substr($c, 0, $-[0]);
            my $until = $i == $#CLAIM_TELLS - 2;   # "cannot go on until you answer" is a wait, whatever negation comes before
            my $plain = $i >= $#CLAIM_TELLS - 2 || "$re" eq "$OWNERSHIP_TELL";   # the "until", imperative and "please" tells: no reporting word governs them
            next if !$until && $before =~ $CLAIM_NEGATION;
            next if !$plain && $before =~ $CLAIM_REPORTED;
            next if $c =~ $CLAIM_SETTLED;
            return 1;
        }
    }
    # Fail closed: a clause in the second person in a sentence that names an item, whose kind the tells above do not
    # recognise, is a claim, unless it is negated or reported, or the sentence reports a settled state ("Your approval on
    # issue 4: confirmed."). The cost is a reworded sentence, never a miss.
    return 1 if $named && !$settled && $c =~ $SECOND_PERSON && $c !~ $CLAIM_NEGATION && $c !~ $CLAIM_REPORTED_FALLBACK;
    return 0;
}

# _claim_scope <sentence> -> the text the sentence's claim takes its items from ('' when it holds no claim).
sub _claim_scope {
    my ($s, $next) = @_;
    $next = '' unless defined $next;
    return '' if $s =~ /\?["')*_\]]*\s*$/;   # a question is an ask, judged by the ask checks
    (my $t = $s) =~ s/"[^"\n]{0,160}"|\xE2\x80\x9C(?:(?!\xE2\x80\x9D).){0,480}?\xE2\x80\x9D/ /g;   # reported words in double quotes, straight or curly (UTF-8 bytes)
    return '' if $t =~ /:\s*(?:\*\*|__)?\s*(?:none|nothing|no\s+one|nobody|none\s+yet|no\s+items?)\b\W*$/i;   # "waiting on you: none"
    my @clauses = _clauses($t);
    return '' if grep { $_ =~ $CLAIM_TAKEN_BACK } @clauses[1 .. $#clauses];
    my $named = refs_in($t) ? 1 : 0;
    # What governs the fail-closed reading only: a settled state, informing wording, or a later "nothing is pending".
    # Informing wording and a later "nothing is pending" yield only when neither this sentence nor the next one holds a
    # request or an ownership word ("For you: story 12 needs a decision.", "I set it up for you. Could you take a look?").
    # Informing wording governs only its own clause ("You can now try story 12; story 14 is on you." still claims 14).
    my $quiet = $t !~ $CLAIM_REQUEST_WORDS && $next !~ $CLAIM_REQUEST_WORDS;
    my $informing = $quiet ? $CLAIM_INFORMING : qr/(?!x)x/;
    my $settled = ($t =~ $CLAIM_SETTLED || ($quiet && grep { $_ =~ $CLAIM_NOTHING_PENDING } @clauses[1 .. $#clauses])) ? 1 : 0;
    my @claiming = map { $clauses[$_] } grep { _clause_claims($clauses[$_], $named, (($settled || $clauses[$_] =~ $informing) ? 1 : 0), $_ == 0) } 0 .. $#clauses;
    return '' unless @claiming;
    my $scope = join(' ', @claiming);
    # A claiming clause that names no item takes the items of the sentence's other clauses that are not negated
    # ("Story 12: your call."); a negated clause never gives its items ("Story 12 is not waiting on you, but ...").
    if (!refs_in($scope)) {
        my $wider = join(' ', grep { $_ !~ $CLAIM_NEGATION } @clauses);
        $scope = $wider if refs_in($wider);
    }
    return $scope;
}

sub notes_in {
    my ($s) = @_;
    my @ids;
    while ($s =~ /\bnotes?\s+(#?\d+(?:\s*(?:,|and|or|&)\s*#?\d+)*)/gi) { my $list = $1; push @ids, map { $_ + 0 } ($list =~ /(\d+)/g); }
    return @ids;
}

my (%claimed, %claimnote, @claimless);
sub _claim_record {
    my ($scope, $excerpt) = @_;
    $excerpt = $scope unless defined $excerpt;
    my @refs = refs_in($scope);
    $claimed{$_} = 1 for @refs;
    $claimnote{$_} = 1 for notes_in($scope), notes_in($excerpt);   # the notes the claim's sentence names, in any clause
    if (!@refs) { (my $x = $excerpt) =~ s/\s+/ /g; $x =~ s/^\s+//; push @claimless, substr($x, 0, 100); }
}
for my $b (0 .. $#blocks) {
    my $block = $blocks[$b];
    # The owner-blocker form, wherever it starts in the block: its claim runs up to its question mark (or the block's
    # end), and the rest of the block is read sentence by sentence as usual.
    if ($block =~ /(?:\*\*|__)?\bblocked on you:/i) {
        my ($head, $rest) = (substr($block, 0, $-[0]), substr($block, $+[0]));
        my $q = index($rest, '?');
        _claim_record($q >= 0 ? substr($rest, 0, $q) : $rest);
        $block = $head . ($q >= 0 ? ' ' . substr($rest, $q + 1) : '');
    }
    # Emphasis that closes right after a sentence mark ("**Three decisions wait on you.** I re-read them") still ends
    # the sentence: the mark is moved past it, so each sentence is judged on its own.
    $block =~ s/([.!?])(\*\*|__)(\s)/$1$3$2/g;
    my @sentences = split /(?<=[.!?])\s+/, $block;
    for my $i (0 .. $#sentences) {
        my $s = $sentences[$i];
        my $scope = _claim_scope($s, $i < $#sentences ? $sentences[$i + 1] : ($b < $#blocks ? $blocks[$b + 1] : ''));
        next if $scope eq '';
        # A lead-in that ends with a colon takes the list items that follow it.
        if ($i == $#sentences && $s =~ /:[\s*_)]*$/) {
            for (my $n = $b + 1; $n <= $#blocks && $islist[$n]; $n++) { $scope .= ' ' . $blocks[$n]; }
        }
        _claim_record($scope, $s);
    }
}

sub order { my ($x) = split /\t/, $a; my ($y) = split /\t/, $b; return $x <=> $y || $a cmp $b; }
sub show { my ($kind, $key) = @_; my ($n, $path) = split /\t/, $key, 2; return $kind . " $n" . (defined $path && $path ne '' ? " $path" : '') . "\n"; }
print show('ask', $_) for sort order keys %asked;
print show('linked', $_) for sort order keys %linked;
print show('claim', $_) for sort order keys %claimed;
print 'claimnote ' . $_ . ' ' . ($linkednote{$_} ? 'linked' : 'bare') . "\n" for sort { $a <=> $b } keys %claimnote;
print "claimless $_\n" for @claimless;
