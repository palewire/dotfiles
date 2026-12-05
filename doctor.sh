#!/usr/bin/env bash
# Check representative setup items without printing private values or signing in.
set -u

failed=false
report() { printf '%-16s %s\n' "$1:" "$2"; }

case "$(uname -s)" in
  Darwin) os=macOS ;;
  Linux) os=Linux ;;
  *) report "FAIL" "Only macOS and Ubuntu are supported"; exit 1 ;;
esac
report "OK" "Operating system: $os"

# Version checks are limited to programs that can report their version locally.
for tool in git jq zsh eza; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    report "FAIL" "$tool is missing"
    failed=true
  elif "$tool" --version </dev/null >/dev/null 2>&1; then
    report "OK" "$tool runs"
  else
    report "FAIL" "$tool is present but could not run"
    failed=true
  fi
done
for tool in brew gh gpg fnm mise uv aws; do
  if command -v "$tool" >/dev/null 2>&1; then
    report "NOT VERIFIED" "$tool is present; its operation was not checked"
  else
    report "FAIL" "$tool is missing"
    failed=true
  fi
done

if [[ -n "${GH_TOKEN:-}${GITHUB_TOKEN:-}" || -f "${GH_CONFIG_DIR:-$HOME/.config/gh}/hosts.yml" ]]; then
  report "NOT VERIFIED" "GitHub sign-in information is present; access was not checked"
else
  report "NOT CONFIGURED" "GitHub sign-in information was not found"
fi
if [[ -f "$HOME/.aws/credentials" || -n "${AWS_ACCESS_KEY_ID:-}${AWS_PROFILE:-}" ]]; then
  report "NOT VERIFIED" "AWS sign-in information is present; access was not checked"
else
  report "NOT CONFIGURED" "AWS sign-in information was not found"
fi
if [[ "$os" == macOS ]]; then
  report "NOT VERIFIED" "1Password sign-in requires a manual check"
fi

# Read only the requested Git setting; never display its value or Git's errors.
git_setting() {
  local status
  setting=""
  if setting="$(git config --global --includes --path --get "$1" 2>/dev/null)"; then
    return 0
  else
    status=$?
    if [[ $status == 1 ]]; then return 1; fi
    return 2
  fi
}

configured_cert=false
check_certificate() {
  local label="$1" path="$2"
  [[ -n "$path" ]] || return
  configured_cert=true
  if [[ -f "$path" && -r "$path" ]]; then
    report "NOT VERIFIED" "$label certificate bundle is readable; validity and trust were not checked"
  else
    report "FAIL" "$label certificate bundle is missing or unreadable"
    failed=true
  fi
}
check_certificate "REQUESTS_CA_BUNDLE" "${REQUESTS_CA_BUNDLE:-}"
check_certificate "NODE_EXTRA_CA_CERTS" "${NODE_EXTRA_CA_CERTS:-}"
check_certificate "CURL_CA_BUNDLE" "${CURL_CA_BUNDLE:-}"

if ! command -v git >/dev/null 2>&1; then
  report "NOT VERIFIED" "Git signing and certificate settings could not be checked"
else
  if git_setting user.signingkey; then
    if [[ -n "$setting" ]]; then
      report "NOT VERIFIED" "Git signing key is configured; key availability and signing were not checked"
    else
      report "NOT CONFIGURED" "Git signing key is empty"
    fi
  else
    status=$?
    if [[ $status == 1 ]]; then
      report "NOT CONFIGURED" "Git signing key was not found"
    else
      report "FAIL" "Git settings could not be read"
      failed=true
    fi
  fi

  if git_setting gpg.format; then
    if [[ "$setting" == x509 ]]; then
      if command -v smimesign >/dev/null 2>&1; then
        report "NOT VERIFIED" "X.509 signing helper is present; signing was not checked"
      else
        report "FAIL" "X.509 signing is configured but smimesign is missing"
        failed=true
      fi
    fi
  else
    status=$?
    if [[ $status != 1 ]]; then
      report "FAIL" "Git signing format could not be read"
      failed=true
    fi
  fi

  if git_setting http.sslCAInfo; then
    check_certificate "Git" "$setting"
  else
    status=$?
    if [[ $status != 1 ]]; then
      report "FAIL" "Git certificate settings could not be read"
      failed=true
    fi
  fi
fi
if ! $configured_cert; then
  report "NOT CONFIGURED" "No custom certificate bundle was found in the checked settings"
fi

echo "This is a partial local check; it does not test sign-ins, keys, certificate trust or network access."
if $failed; then exit 1; fi
