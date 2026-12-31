#!/usr/bin/perl
# Reads a config file on stdin and writes it to stdout with secrets replaced by
# [REDACTED]. Only the secret value is replaced, so shell files stay valid.
# When unsure, it redacts too much rather than too little.
use strict;
use warnings;

my $R = '[REDACTED]';
local $/;
my $text = <STDIN>;
$text = '' unless defined $text;

# True for names such as DB_PASS, PGPASSWORD, apiKey, --auth-token.
sub is_secret_name {
    my ($name) = @_;
    return 0 if $name =~ /^(?:OLD)?PWD$/;
    return 1 if $name =~ /password|passwd|passphrase|secret|token|credential|api[_-]?key|private[_-]?key|access[_-]?key/i;
    (my $words = $name) =~ s/([a-z0-9])([A-Z])/$1_$2/g;
    return 1 if $words =~ /(?:^|[_.-])(?:\w*pass|pwd|keys?|creds?|auth|pat|pw)(?:$|[_.-])/i;
    return 0;
}

# The quote character that is still open at the end of $line, or ''.
sub open_quote {
    my ($line) = @_;
    my $q = '';
    while ($line =~ /(\\.|["'])/g) {
        my $c = $1;
        next if length $c > 1 && $q ne "'";
        $c = substr($c, -1);
        next unless $c =~ /["']/;
        if    ($q eq '')  { $q = $c }
        elsif ($q eq $c)  { $q = '' }
    }
    return $q;
}

my $dq = qr/"(?:[^"\\]|\\.)*"/s;
my $sq = qr/'[^']*'/;
my $parens;
{
    use re 'eval';
    $parens = qr/\((?:[^()"'\\]|\\.|$dq|$sq|(??{ $parens }))*\)/s;
}
# A shell value, depending on the quote it sits in.
my %value = (
    ''  => qr/(?:$dq|$sq|`[^`]*`|\$?$parens|\\.|[^\s"'`;&|()<>\\])*/s,
    "'" => qr/(?:"[^"'\n]*"|[^\s"';&|])*/,
    '"' => qr/(?:\\"(?:(?!\\")[^"\n])*\\"|'[^'"\n]*'|`[^`"\n]*`|\$$parens|\\[^"\n]|[^\s"';&|\\])*/,
);

# Replaces the value that starts at $pos in $$ref. Returns the new position.
sub redact_value {
    my ($ref, $pos) = @_;
    my $before = substr($$ref, 0, $pos);
    $before =~ s/.*\n//s;
    my $q = open_quote($before);
    pos($$ref) = $pos;
    $$ref =~ /\G$value{$q}/gc;
    my $end = pos($$ref) // $pos;
    # Stuck on a quote without a partner: drop the rest of the line.
    if (substr($$ref, $end, 1) =~ /["'`\\(]/ && substr($$ref, $end, 1) ne $q) {
        $$ref =~ /\G[^\n]*/gc;
        $end = pos($$ref) // $end;
    }
    return $pos if $end == $pos;
    substr($$ref, $pos, $end - $pos) = $R;
    return $pos + length $R;
}

# Finds each match of $re (name in $1), and redacts the value after it.
sub redact_after {
    my ($re) = @_;
    my $from = 0;
    while (1) {
        pos($text) = $from;
        last unless $text =~ /$re/g;
        my $end = pos($text);
        my $next = $+[1];
        if (is_secret_name($1)) {
            $from = redact_value(\$text, $end);
            $from = $end if $from < $end;
        } else {
            $from = $next;
        }
    }
}

# Private key blocks
$text =~ s/-----BEGIN [A-Z ]*PRIVATE KEY-----.*?(?:-----END [A-Z ]*PRIVATE KEY-----|\z)/$R/gs;

# Lines that load a secrets file. ':' keeps an if-block valid.
$text =~ s/^([ \t]*)((?:source|\.)[ \t]+[^#\n]*\.(?:env|secrets)(?:\.[\w.-]+)?(?:[ \t"'].*)?)$/$1: # [REDACTED source] $2/gm;

# Passwords and tokens in URLs
$text =~ s{(://)[^\s'"/@:]*:(?!\d+/)[^\s'"]*@}{$1$R@}g;
$text =~ s{(https?://)(?!\Q$R\E)[^\s'"/@:]+@}{$1$R@}gi;

# Known token formats
$text =~ s/\b(?:sk-[\w-]{8,}|[rs]k_live_\w{8,}|gh[pousr]_\w{20,}|github_pat_\w{20,}|glpat-[\w-]{16,}|npm_\w{30,}|hf_\w{20,}|xox[a-z]-[\w-]{8,}|A[KS]IA[0-9A-Z]{16}|AIza[\w-]{30,}|eyJ[\w-]{10,}\.[\w-]+\.[\w-]+)/$R/g;

# ${TOKEN:-default}
$text =~ s/(\$\{(\w+):?[-=+])([^}\n]+)\}/is_secret_name($2) ? "$1$R}" : $&/ge;

# HTTP headers and "name": "value" pairs
$text =~ s/((?:Authorization|Cookie)["']?[ \t]*:[ \t]*["']?)[^"'\n]+/$1$R/gi;
$text =~ s/\b(Bearer|Basic)[ \t]+[\w.~+\/=-]{6,}/$1 $R/gi;
$text =~ s/(([\w-]+)(?:["'][ \t]*:[ \t]*["']?|:[ \t]+["']?))([^"'\s][^"'\n]*)/is_secret_name($2) ? "$1$R" : $&/ge;

# NAME=value, --flag=value, NAME = value, setenv NAME value, --flag value
redact_after(qr/([\w.-]+)\+?=/);
redact_after(qr/^[ \t]*([\w.-]+)[ \t]*=[ \t]*/m);
redact_after(qr/\bsetenv[ \t]+(\w+)[ \t]+/);
redact_after(qr/(?<![\w-])--([\w-]+)[ \t]+(?!-)/);

# netrc entries, and commands that take a password as an option
$text =~ s/(\blogin[ \t]+\S+[ \t]+password[ \t]+)\S+/$1$R/g;
$text =~ s/(\bcurl\b[^\n]*?[ \t](?:-u|--user)[ \t]*["']?)[^\s"':]+:[^\s"']+/$1$R/g;
$text =~ s/(\b(?:mysql|mysqldump|mysqladmin|mariadb)\b[^\n]*?[ \t]-p)[^\s"']+/$1$R/g;
$text =~ s/(\bsshpass[ \t]+-p[ \t]*)(?:$dq|$sq|[^\s"']+)/$1$R/g;

print $text;
