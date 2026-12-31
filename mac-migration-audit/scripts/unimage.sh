#!/usr/bin/env bash
# unimage.sh — Restore environment on destination Mac from migration bundle.
# Usage: unimage.sh <bundle-dir> [--dry-run]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/homebrew.sh
source "$SCRIPT_DIR/lib/homebrew.sh"

DRY_RUN=false
BUNDLE_DIR=""

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=true ;;
    -*) echo "Unknown flag: $arg" >&2; exit 1 ;;
    *)
      if [[ -z "$BUNDLE_DIR" ]]; then
        BUNDLE_DIR="$arg"
      else
        echo "Unexpected argument: $arg" >&2
        exit 1
      fi
      ;;
  esac
done

if [[ -z "$BUNDLE_DIR" || ! -d "$BUNDLE_DIR" ]]; then
  echo "Usage: unimage.sh <bundle-dir> [--dry-run]" >&2
  exit 1
fi

STEP=0
TOTAL_STEPS=6

confirm() {
  if $DRY_RUN; then
    echo "  [dry-run] confirm: $1"
    return 0
  fi
  read -r -p "$1 [y/N] " ans
  [[ "$ans" =~ ^[Yy]$ ]]
}

# Redaction can break an unusual line. A broken shell file stops new terminals
# from starting properly, so check the syntax before restoring it.
shell_syntax_ok() {
  local src="$1"
  case "$(basename "$src")" in
    .z*) ! command -v zsh &>/dev/null || zsh -n "$src" 2>/dev/null ;;
    .bash*) bash -n "$src" 2>/dev/null ;;
    *) return 0 ;;
  esac
}

restore_dotfile() {
  local src="$1" dest="$2" backup
  if ! shell_syntax_ok "$src"; then
    echo "  Skipped $dest — syntax error in $src. Copy it by hand."
    return 0
  fi
  if [[ -f "$dest" ]] && cmp -s "$src" "$dest"; then
    echo "  Unchanged $dest"
    return 0
  fi
  if $DRY_RUN; then
    echo "  [dry-run] cp $src $dest"
  else
    mkdir -p "$(dirname "$dest")"
    if [[ -f "$dest" ]]; then
      # A new name each time, so a second run keeps the first backup.
      backup="$(mktemp "${dest}.bak-$(date +%Y%m%d-%H%M%S)-XXXX")"
      cp -p "$dest" "$backup"
      echo "  Backed up $dest -> $backup"
    fi
    cp "$src" "$dest"
    echo "  Restored $dest"
  fi
  if grep -qF '[REDACTED' "$src"; then
    echo "  Fill in the removed secrets in $dest, on lines: $(grep -nF '[REDACTED' "$src" | cut -d: -f1 | tr '\n' ' ')"
  fi
}

step() {
  STEP=$((STEP + 1))
  echo
  echo "================================================="
  echo "Mac Migration Assistant"
  echo "================================================="
  echo
  echo "Step $STEP/$TOTAL_STEPS"
  echo "$1"
  echo
}

step "Validate bundle"
"$SCRIPT_DIR/validate-bundle.sh" "$BUNDLE_DIR" || exit 1
echo "Status: Completed."

step "Install Homebrew"
if command -v brew &>/dev/null; then
  echo "Status: Already installed."
  setup_brew_shellenv
elif $DRY_RUN; then
  echo "Status: Running..."
  install_homebrew true || echo "Skipped."
else
  echo "Status: Waiting for user confirmation."
  install_homebrew false || echo "Skipped — some restore steps will not work without Homebrew."
fi
echo "Completed."

step "Install packages from Brewfile"
if [[ -f "$BUNDLE_DIR/Brewfile" ]]; then
  echo "Status: Running..."
  if confirm "Run brew bundle install from captured Brewfile?"; then
    if $DRY_RUN; then
      echo "  [dry-run] brew bundle install --file=$BUNDLE_DIR/Brewfile"
    else
      brew bundle install --file="$BUNDLE_DIR/Brewfile"
    fi
  else
    echo "Skipped."
  fi
else
  echo "Status: No Brewfile found — skipped."
fi
echo "Completed."

step "Restore shell dotfiles"
if [[ -d "$BUNDLE_DIR/dotfiles" ]]; then
  echo "Status: Waiting for user confirmation."
  if confirm "Restore dotfiles from bundle? Existing files will be backed up first."; then
    # Most dotfiles start with a dot, which a plain * does not match.
    for src in "$BUNDLE_DIR/dotfiles/".[!.]* "$BUNDLE_DIR/dotfiles/"*; do
      [[ -f "$src" ]] || continue
      name=$(basename "$src")
      [[ "$name" == ".DS_Store" ]] && continue
      if [[ "$name" == "starship.toml" ]]; then
        restore_dotfile "$src" "$HOME/.config/starship.toml"
      else
        restore_dotfile "$src" "$HOME/$name"
      fi
    done
  else
    echo "Skipped."
  fi
else
  echo "Status: No dotfiles in bundle — skipped."
fi
echo "Completed."

step "Install IDE extensions"
if [[ -f "$BUNDLE_DIR/extensions/vscode.txt" ]] && command -v code &>/dev/null; then
  if confirm "Install VS Code extensions from bundle?"; then
    while IFS= read -r ext; do
      [[ -n "$ext" ]] || continue
      if $DRY_RUN; then
        echo "  [dry-run] code --install-extension $ext"
      else
        code --install-extension "$ext"
      fi
    done < "$BUNDLE_DIR/extensions/vscode.txt"
  fi
fi
if [[ -f "$BUNDLE_DIR/extensions/cursor.txt" ]] && command -v cursor &>/dev/null; then
  if confirm "Install Cursor extensions from bundle?"; then
    while IFS= read -r ext; do
      [[ -n "$ext" ]] || continue
      if $DRY_RUN; then
        echo "  [dry-run] cursor --install-extension $ext"
      else
        cursor --install-extension "$ext"
      fi
    done < "$BUNDLE_DIR/extensions/cursor.txt"
  fi
fi
echo "Completed."

step "Manual steps reminder"
echo "Status: Review required."
echo
echo "The following cannot be automated — see Manual_Steps.md (generate with agent):"
echo "  - SSH private keys (copy securely from old Mac)"
echo "  - GitHub/GitLab login and MFA"
echo "  - App Store applications"
echo "  - Browser passwords and extensions requiring login"
echo "  - iCloud / cloud storage sync verification"
echo
if [[ -f "$BUNDLE_DIR/raw/git-repos.txt" ]]; then
  echo "Git repos to clone (from audit):"
  head -20 "$BUNDLE_DIR/raw/git-repos.txt" | while IFS='|' read -r path _rest; do
    echo "  - $path"
  done
  count=$(wc -l < "$BUNDLE_DIR/raw/git-repos.txt" | tr -d ' ')
  [[ "$count" -gt 20 ]] && echo "  ... and $((count - 20)) more"
fi
echo
echo "Completed."

echo
echo "================================================="
echo "unimage.sh finished"
$DRY_RUN && echo "(dry-run — no changes made)"
echo "================================================="
