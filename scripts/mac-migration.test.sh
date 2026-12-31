#!/usr/bin/env bash
# Tests redaction and dotfile restore with fake secrets and a temporary home.
# Every fake secret contains LEAK, so a leak is easy to find.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)/mac-migration-audit/scripts"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
FAILED=0
ok() { if "${@:2}"; then echo "PASS $1"; else echo "FAIL $1"; FAILED=1; fi; }
not() { ! "$@"; }
source "$ROOT/lib/common.sh"

# --- Secrets that must go ---
cat > "$T/secrets.zsh" <<'E'
export PASSWORD=LEAK1
export DB_PASS="LEAK2 LEAK2b"
DB_PWD='LEAK3 LEAK3b'
export PGPASSWORD=LEAK4 MYSQL_PWD=LEAK4b
export DATABASE_URL=postgres://user:LEAK5@host/db
export REDIS_URL="redis://:LEAK/6@host:6379"
git clone https://LEAK7@github.com/a/b
alias db='PASSWORD=LEAK8 psql -h host'
alias db2="DB_PASS='LEAK9 LEAK9b' psql"
alias db3="DB_PASS=\"LEAK10 LEAK10b\" psql"
export apiKey=LEAK11 authToken=LEAK11b
tool --password LEAK12 --token=LEAK12b --auth-token "LEAK12c LEAK12d"
curl -u me:LEAK13 https://x.test
curl -H "Authorization: Basic LEAK14aaaa" -H 'X-Api-Key: LEAK14b' https://x.test
curl -d '{"password":"LEAK15"}' "https://x.test/?token=LEAK15b&page=2"
mysql -u root -pLEAK16 shop
export MY_TOKEN="${MY_TOKEN:-LEAK17}"
export MY_SECRET="LEAK18
LEAK18b"
export MY_KEY=$(echo LEAK19 | cat)
if true; then
  export CLIENT_SECRET=LEAK20; fi
  source ~/.secrets.env
if true; then
  source ~/work.secrets
fi
tokens=(LEAK21 LEAK21b)
# old: export PASSWORD=LEAK22
export PASSWORD=LEAK23\ LEAK23b
export PASS="a\"LEAK24"
export SSH_KEY="-----BEGIN OPENSSH PRIVATE KEY-----
LEAK25
-----END OPENSSH PRIVATE KEY-----"
f() { local password="LEAK26"; echo "$password"; }
E
redact_file_to "$T/secrets.zsh" "$T/secrets.out"
leaks="$(grep -n LEAK "$T/secrets.out")"; [[ -z "$leaks" ]] || echo "$leaks"
ok "no fake secret is left in a shell file" test -z "$leaks"
ok "the test file is valid zsh to begin with" zsh -n "$T/secrets.zsh"
ok "the redacted file is still valid zsh" zsh -n "$T/secrets.out"
ok "text after a secret is kept" grep -q "psql -h host'" "$T/secrets.out"

printf '%s\n' 'PASSWORD=LEAK1' '0 1 * * * DB_PASS=LEAK2 /bin/backup --password LEAK3' \
  '5 * * * * curl https://u:LEAK4@h.test' 'password = "LEAK5"' 'machine h login u password LEAK6' > "$T/cron"
redact_file_to "$T/cron" "$T/cron.out"
ok "no fake secret is left in cron, toml and netrc lines" not grep -n LEAK "$T/cron.out"
ok "the cron command is kept" grep -q '/bin/backup' "$T/cron.out"

# --- Ordinary lines that must not change ---
cat > "$T/plain" <<'E'
export PATH="$HOME/bin:$PATH"
export EDITOR=vim LANG=en_US.UTF-8
export KEYTIMEOUT=1
bindkey '^[[A' history-search-backward
key[Home]="$terminfo[khome]"
alias ll='ls -la' # don't remove
export AUTHOR="Sam Doe"
export API_URL=http://localhost:8080/v1/items@2
git clone ssh://git@github.com/a/b.git
OLDPWD=/tmp
eval "$(brew shellenv)"
brew "node@22"
cask "example", args: { appdir: "/Applications" }
E
redact_file_to "$T/plain" "$T/plain.out"
ok "ordinary lines do not change" diff "$T/plain" "$T/plain.out"

mkdir "$T/nobin"
(PATH="$T/nobin"; redact_stream < "$T/cron" > /dev/null 2>&1) && r=1 || r=0
ok "redaction reports an error without perl" test "$r" = 0

# --- Restore ---
B="$T/bundle"; H="$T/home"; mkdir -p "$B/raw" "$B/dotfiles" "$H"
echo '{"secrets_included": false}' > "$B/manifest.json"
for f in os-hardware homebrew dev-tools git-config ssh-inventory applications git-repos; do echo "Homebrew not installed" > "$B/raw/$f.txt"; done
for f in .zshrc .zprofile .bashrc .gitignore_global starship.toml; do echo "# new $f" > "$B/dotfiles/$f"; done
echo 'export DB_PASS=[REDACTED]' >> "$B/dotfiles/.zshrc"
echo 'if true; then' > "$B/dotfiles/.zshenv"
echo '# first' > "$H/.zshrc"; echo '# mine' > "$H/.zshenv"
restore() { yes | HOME="$H" "$ROOT/unimage.sh" "$B" "$@" 2>&1; }
restore --dry-run > "$T/dry.log"
ok "dry run lists .zshrc" grep -q 'dry-run.*\.zshrc' "$T/dry.log"
ok "dry run changes nothing" test "$(cat "$H/.zshrc")$(ls -A "$H" | wc -l | tr -d ' ')" = "# first2"
restore > "$T/run.log"
for f in .zshrc .zprofile .bashrc .gitignore_global; do ok "restores $f" cmp -s "$B/dotfiles/$f" "$H/$f"; done
ok "restores starship.toml" cmp -s "$B/dotfiles/starship.toml" "$H/.config/starship.toml"
ok "names the line with a removed secret" grep -q '\.zshrc, on lines: 2' "$T/run.log"
ok "does not restore a broken shell file" grep -qx '# mine' "$H/.zshenv"
echo '# second' > "$H/.zshrc"; restore > /dev/null
ok "a second run keeps both backups" test "$(cat "$H"/.zshrc.bak-* | sort | tr '\n' ' ')" = "# first # second "
restore > "$T/again.log"
ok "a repeated run changes nothing" test "$(ls "$H"/.zshrc.bak-* | wc -l | tr -d ' ')" = 2
ok "restore finishes" grep -q 'unimage.sh finished' "$T/again.log"

[[ $FAILED -eq 0 ]] && echo "All tests passed" || { echo "Some tests failed"; exit 1; }
