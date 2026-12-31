#!/usr/bin/env bash
# Shared helpers: safe execution (no eval) and secret redaction.

COMMON_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Filter: stdin to stdout, with secrets replaced by [REDACTED].
redact_stream() {
  perl "$COMMON_LIB_DIR/redact.pl"
}

# Redact a shell/config file. If redaction fails, nothing is written to dest.
redact_file_to() {
  local src="$1" dest="$2" tmp
  [[ -f "$src" ]] || return 0
  tmp="$(mktemp "${dest}.XXXXXX")" || return 1
  if redact_stream < "$src" > "$tmp"; then
    mv "$tmp" "$dest"
  else
    rm -f "$tmp"
    echo "Could not redact $src — not copied" >&2
    return 1
  fi
}

safe_mkdir_p() {
  local dir="$1"
  local dry_run="${2:-false}"
  if [[ "$dry_run" == "true" ]]; then
    echo "[dry-run] mkdir -p $dir"
  else
    mkdir -p "$dir"
  fi
}

safe_cp() {
  local src="$1" dest="$2"
  local dry_run="${3:-false}"
  if [[ "$dry_run" == "true" ]]; then
    echo "[dry-run] cp $src $dest"
  else
    safe_mkdir_p "$(dirname "$dest")" false
    cp -a "$src" "$dest"
  fi
}

safe_cp_redacted() {
  local src="$1" dest="$2"
  local dry_run="${3:-false}"
  if [[ ! -f "$src" ]]; then
    return 0
  fi
  if [[ "$dry_run" == "true" ]]; then
    echo "[dry-run] redact and copy $src -> $dest"
  else
    safe_mkdir_p "$(dirname "$dest")" false
    redact_file_to "$src" "$dest"
  fi
}

write_manifest_json() {
  local dest="$1"
  local hostname="$2"
  local macos_version="$3"
  local hardware="$4"
  local created_at
  created_at="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

  if command -v jq &>/dev/null; then
    jq -n \
      --arg version "1.0" \
      --arg created_at "$created_at" \
      --arg hostname "$hostname" \
      --arg macos_version "$macos_version" \
      --arg hardware "$hardware" \
      '{
        version: $version,
        created_at: $created_at,
        hostname: $hostname,
        macos_version: $macos_version,
        hardware: $hardware,
        bundle_type: "mac-migration-audit",
        read_only_audit: true,
        secrets_included: false
      }' > "$dest"
  else
    # Fallback: escape double quotes in string fields
    local esc_hardware esc_hostname
    esc_hardware="${hardware//\"/\\\"}"
    esc_hostname="${hostname//\"/\\\"}"
    cat > "$dest" <<EOF
{
  "version": "1.0",
  "created_at": "$created_at",
  "hostname": "$esc_hostname",
  "macos_version": "$macos_version",
  "hardware": "$esc_hardware",
  "bundle_type": "mac-migration-audit",
  "read_only_audit": true,
  "secrets_included": false
}
EOF
  fi
}
