#!/usr/bin/env bash
# Build one certificate bundle for tools that ignore the Mac's keychain (Node, Python
# requests, uv and similar), so they trust the company's web proxy. It copies public
# certificates only: the Mac's built-in trusted roots plus the Zscaler and Thomson
# Reuters certificates that company IT has already installed in the system keychain.
# .zshrc points NODE_EXTRA_CA_CERTS, REQUESTS_CA_BUNDLE and SSL_CERT_FILE at the result.
#
# Usage:
#   scripts/company-certs.sh            build or refresh ~/.company-ca/ca-bundle.pem
#   scripts/company-certs.sh --dry-run  say what would happen, change nothing
#
# Does nothing on Ubuntu, and nothing on a Mac that lacks the company certificates.
set -euo pipefail

dry_run=false
for arg in "$@"; do
  case "$arg" in
    --dry-run) dry_run=true ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

if [[ "$(uname -s)" != Darwin ]]; then echo "skipped:        company certificates (macOS only)"; exit 0; fi

system_keychain=/Library/Keychains/System.keychain
roots_keychain=/System/Library/Keychains/SystemRootCertificates.keychain
dest_dir="$HOME/.company-ca"
dest="$dest_dir/ca-bundle.pem"
# Certificate names to copy from the system keychain. Names only: no keys are touched.
names=("Zscaler Root" "Thomson Reuters Root" "Thomson Reuters Server CA1")

company="$(mktemp)"
trap 'rm -f "$company" "${tmp:-}"' EXIT
for name in "${names[@]}"; do
  security find-certificate -a -p -c "$name" "$system_keychain" >> "$company" 2>/dev/null || true
done
count="$(grep -c 'BEGIN CERTIFICATE' "$company" || true)"
if [[ $count -eq 0 ]]; then
  echo "skipped:        company certificates (none found in the system keychain)"
  exit 0
fi

if $dry_run; then echo "would build:    .company-ca/ca-bundle.pem ($count company certificates)"; exit 0; fi

mkdir -p "$dest_dir"
tmp="$(mktemp "$dest_dir/.bundle.XXXXXX")"
{ security find-certificate -a -p "$roots_keychain"; cat "$company"; } > "$tmp"
if ! grep -q 'BEGIN CERTIFICATE' "$tmp"; then echo "PROBLEM:        could not read the Mac's trusted roots" >&2; exit 1; fi
chmod 644 "$tmp"
if [[ -f $dest ]] && cmp -s "$tmp" "$dest"; then echo "up to date:     .company-ca/ca-bundle.pem"; exit 0; fi
mv "$tmp" "$dest"
echo "built:          .company-ca/ca-bundle.pem ($count company certificates plus the Mac's roots)"
