#!/usr/bin/env bash
# Checks scripts/gateway-check.sh with a stand-in curl and a made-up address.
# No network call is made and no real private file is read.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
export HOME="$scratch/home"
mkdir -p "$HOME" "$scratch/bin"
fail() { echo "FAIL: $*" >&2; exit 1; }
script="$repo/scripts/gateway-check.sh"

# curl stand-in: prints what TEST_CURL_OUT says and exits with TEST_CURL_RC.
cat > "$scratch/bin/curl" <<'STUB'
#!/bin/sh
printf '%s' "${TEST_CURL_OUT:-}"
exit "${TEST_CURL_RC:-0}"
STUB
# dig stand-in: the Zscaler resolver (100.64.x) answers with a private address, others with nothing.
cat > "$scratch/bin/dig" <<'STUB'
#!/bin/sh
case "$*" in
  *@100.64.*) printf 'host.example.\t300\tIN\tA\t100.64.1.1\n' ;;
  *@10.9.*) echo ";; communications error: timed out; no servers could be reached" ;;
esac
STUB
cat > "$scratch/bin/scutil" <<'STUB'
#!/bin/sh
printf '  nameserver[0] : 100.64.0.1\n  nameserver[0] : 100.100.100.100\n  nameserver[0] : 192.168.0.1\n  nameserver[0] : 10.9.8.7\n'
STUB
chmod +x "$scratch/bin/curl" "$scratch/bin/dig" "$scratch/bin/scutil"
export PATH="$scratch/bin:$PATH"

# 1. No private file: says what to add and fails.
if "$script" >"$scratch/out" 2>&1; then fail "passed without an address"; fi
grep -q "NOT CONFIGURED" "$scratch/out" || fail "missing the not-configured message"

printf "ANTHROPIC_BASE_URL='https://synthetic-gateway.invalid/v1'\n" > "$HOME/.zshrc.local"

# 2. Reachable over Zscaler's private tunnel range.
TEST_CURL_OUT="100.64.1.1 200" "$script" >"$scratch/out" 2>&1 || fail "reachable case failed"
grep -q "OK" "$scratch/out" || fail "OK verdict missing"
grep -q "Zscaler private tunnel" "$scratch/out" || fail "tunnel address not recognized"

# 3. Name not found (curl exit 6): points at DNS and ZPA.
if TEST_CURL_OUT=" 000" TEST_CURL_RC=6 "$script" >"$scratch/out" 2>&1; then fail "passed when the name was not found"; fi
grep -q "name could not be found" "$scratch/out" || fail "name-not-found message missing"
grep -q "ZPA" "$scratch/out" || fail "ZPA hint missing"

# 4. Certificate not trusted (curl exit 60): points at make certs.
if TEST_CURL_OUT=" 000" TEST_CURL_RC=60 "$script" >"$scratch/out" 2>&1; then fail "passed on a certificate error"; fi
grep -q "make certs" "$scratch/out" || fail "certificate hint missing"

# 4b. The lookup report tells the DNS servers apart.
TEST_CURL_OUT=" 000" TEST_CURL_RC=6 "$script" >"$scratch/out" 2>&1 || true
grep -q "Zscaler resolver .* Zscaler private tunnel" "$scratch/out" || fail "Zscaler resolver answer not reported"
grep -q "network resolver (192.168.x.x) .* no address" "$scratch/out" || fail "empty answer not reported"
grep -q "network resolver (10.9.x.x) .* no reply" "$scratch/out" || fail "unreachable DNS server not reported"

# 4c. Zscaler finds the name, Tailscale's DNS says nothing, and the lookup failed: print the fix.
grep -q "tailscale set --accept-dns=false" "$scratch/out" || fail "Tailscale fix not suggested"
# ...but not when the gateway was reachable.
TEST_CURL_OUT="100.64.1.1 200" "$script" >"$scratch/out" 2>&1 || fail "reachable case failed"
if grep -q "accept-dns" "$scratch/out"; then fail "Tailscale fix suggested although the gateway answered"; fi

# 5. The address is never printed.
for rc in 0 6 60; do
  TEST_CURL_OUT="10.1.2.3 200" TEST_CURL_RC=$rc "$script" >"$scratch/out" 2>&1 || true
  if grep -q "synthetic-gateway" "$scratch/out"; then fail "the address was printed"; fi
done
echo "Gateway check tests passed."
