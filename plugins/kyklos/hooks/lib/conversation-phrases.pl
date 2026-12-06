# conversation-phrases.pl -- the Perl face of the conversation phrase catalogs (shared/src/DogmaSolutions.Kyklos.Settings/
# Rules/Phrases, one catalog per language), read from conversation-phrases.generated.tsv beside this file, which the C#
# tests write and check. A Perl reader loads it with
#     require(dirname(__FILE__) . '/conversation-phrases.pl');
# and asks:
#   KyklosConversationPhrases::rule_phrase($key)   the key's patterns of the active languages as one compiled qr//i
#   KyklosConversationPhrases::languages()         the active language codes, English first
#   KyklosConversationPhrases::engines($key)       the engines that read the key (grep, awk, perl, dotnet)
#   KyklosConversationPhrases::normalize($text)    line ends, typographic apostrophes and accents in composed form
# The text a reader matches must be decoded (characters, not UTF-8 bytes) and normalized, as the patterns are.
#
# The active languages are the setting KYKLOS_CONVERSATION_LANGUAGES (codes separated by ';'), or the table's default
# when it is unset or blank; a code is trimmed and folded to lower case, an unknown code is ignored with one warning line
# naming it, and English is always matched, first (the same rule as ConversationLanguages.Parse and rulebook.sh).
# The owner placeholder is filled with the owner's role and account names from KYKLOS_OWNER_NAMES (separated by ';' or
# ','; default "owner"), each escaped; with none it becomes a pattern that never matches.
# A missing or unreadable table, a table with no default list, and an unknown key stop the reader (die, naming the file
# or the key), so its callers fail closed instead of matching with no phrases or a stale copy.
package KyklosConversationPhrases;
use strict;
use warnings;
# Unicode rules for the compiled patterns: an accented letter is a word character and folds case (È matches è), as in
# .NET and grep under a UTF-8 locale.
use feature 'unicode_strings';
use File::Basename qw(dirname);
use Unicode::Normalize qw(NFC);

my $TABLE = dirname(__FILE__) . '/conversation-phrases.generated.tsv';
my (%rows, %keys, %engines, @known, @active, $loaded);

sub _trim { my ($s) = @_; $s =~ s/^\s+|\s+$//g; return $s; }

sub _load {
    return if $loaded;
    # [RiskMitigation RA-03] a missing or broken table stops the reader by name; a guard never matches with no phrases.
    open(my $fh, '<:encoding(UTF-8)', $TABLE) or die "conversation-phrases: the phrase table $TABLE cannot be read\n";
    my $default;
    local $/ = "\n";   # line by line, whatever record separator the caller set (a reader may slurp its own input)
    while (my $line = <$fh>) {
        $line =~ s/\r?\n\z//;
        next if $line eq '' || $line =~ /^#/;
        my ($key, $lang, $pattern) = split /\t/, $line, 3;
        die "conversation-phrases: the phrase table $TABLE holds a line that is not key, language, pattern\n" unless defined $pattern;
        if ($key eq '@default-languages') { $default = $pattern; next; }
        if ($key eq '@engines') { $engines{$lang} = $pattern; next; }
        $rows{"$key\t$lang"} = $pattern;
        $keys{$key} = 1;
        push @known, $lang unless grep { $_ eq $lang } @known;
    }
    close($fh);
    die "conversation-phrases: the phrase table $TABLE holds no default language list\n" unless defined $default;
    my $value = $ENV{KYKLOS_CONVERSATION_LANGUAGES} // '';
    $value = $default if $value !~ /[^\s;]/;
    @active = ('en');
    for my $raw (split /;/, $value) {
        my $name = _trim($raw);
        next if $name eq '';
        my $code = lc $name;
        if (!grep { $_ eq $code } @known) {
            warn "kyklos: KYKLOS_CONVERSATION_LANGUAGES names the unknown language code \"$name\"; it is ignored (known: @known).\n";
        } elsif (!grep { $_ eq $code } @active) {
            push @active, $code;
        }
    }
    $loaded = 1;
}

sub languages { _load(); return @active; }

# engines($key) -> the engines that read the key, as the table names them (grep, awk, perl, dotnet); empty for an
# unknown key.
sub engines { my ($key) = @_; _load(); return split /,/, ($engines{$key // ''} // ''); }

# rule_phrase($key) -> the key's pattern of every active language that uses it, joined in a branch reset group
# "(?|(?:p1)|(?:p2))", so a capturing group a key declares is $1 in every language; compiled case-insensitive.
sub rule_phrase {
    my ($key) = @_;
    _load();
    die "conversation-phrases: the phrase table $TABLE holds no key \"$key\"\n" unless defined $key && $keys{$key};
    my $names = $ENV{KYKLOS_OWNER_NAMES} // 'owner';
    utf8::decode($names);
    my @owners = grep { length } map { my $n = _trim($_); $n =~ s/^@//; $n } split /[;,]/, $names;
    my $owner = @owners ? join('|', map { quotemeta } @owners) : '(?!x)x';
    my @parts;
    for my $code (@active) {
        my $pattern = $rows{"$key\t$code"};
        next unless defined $pattern;
        $pattern =~ s/\{\{owner\}\}/$owner/g;
        push @parts, "(?:$pattern)";
    }
    die "conversation-phrases: no active language fills the key \"$key\"\n" unless @parts;
    my $joined = '(?|' . join('|', @parts) . ')';
    return qr/$joined/i;
}

# normalize($text) -> the decoded text with Windows and old Mac line ends as LF, the typographic apostrophes (U+2019,
# U+2018, U+02BC) as a straight one, and in composed form (NFC), as ConversationPhrases.Normalize does.
sub normalize {
    my ($text) = @_;
    $text = '' unless defined $text;
    $text =~ s/\r\n?/\n/g;
    $text =~ tr/\x{2019}\x{2018}\x{02BC}/'''/;
    return NFC($text);
}

1;
