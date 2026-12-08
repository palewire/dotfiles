#!/usr/bin/env bash
# Checks scripts/company-certs.sh with a stand-in `security` command and made-up
# certificates. No real keychain is read or changed.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home"
mkdir -p "$HOME" "$scratch/bin"
fail() { echo "FAIL: $*" >&2; exit 1; }

for n in zs tr srv sysroot; do
  openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj "/CN=synthetic-$n" \
    -keyout /dev/null -out "$scratch/$n.pem" 2>/dev/null
done
printf '#!/bin/sh\necho Darwin\n' > "$scratch/bin/uname"
cat > "$scratch/bin/security" <<STUB
#!/bin/sh
# Last argument is the keychain; the -c argument is the name asked for.
for last; do :; done
case "\$last" in
  *SystemRootCertificates*) cat "$scratch/sysroot.pem"; exit 0 ;;
esac
[ "\${TEST_NO_COMPANY:-0}" = 0 ] || exit 44
case "\$*" in
  *"Zscaler Root"*) cat "$scratch/zs.pem" ;;
  *"Thomson Reuters Root"*) cat "$scratch/tr.pem" ;;
  *"Thomson Reuters Server CA1"*) cat "$scratch/srv.pem" ;;
esac
STUB
chmod +x "$scratch/bin/"*
export PATH="$scratch/bin:$PATH"
script="$repo/scripts/company-certs.sh"
bundle="$HOME/.company-ca/ca-bundle.pem"

TEST_NO_COMPANY=1 "$script" > "$scratch/out" 2>&1 || fail "run without company certificates failed"
grep -q "none found" "$scratch/out" || fail "missing the 'none found' note"
[[ ! -e $bundle ]] || fail "a bundle was built without company certificates"

"$script" --dry-run > "$scratch/out" 2>&1 || fail "dry run failed"
grep -q "would build" "$scratch/out" || fail "dry run did not say what it would do"
[[ ! -e $bundle ]] || fail "dry run wrote the bundle"

"$script" > "$scratch/out" 2>&1 || fail "build failed"
[[ "$(grep -c 'BEGIN CERTIFICATE' "$bundle")" == 4 ]] || fail "expected 3 company certificates plus 1 root"
grep -q "3 company certificates" "$scratch/out" || fail "wrong company certificate count"

"$script" > "$scratch/out" 2>&1 || fail "second run failed"
grep -q "up to date" "$scratch/out" || fail "second run was not a no-op"

printf '#!/bin/sh\necho Linux\n' > "$scratch/bin/uname"
rm -rf "$HOME/.company-ca"
"$script" > "$scratch/out" 2>&1 || fail "run on Linux failed"
[[ ! -e $bundle ]] || fail "a bundle was built on Linux"
echo "Company certificate tests passed."
