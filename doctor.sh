#!/usr/bin/env bash
# Check representative setup items locally without changing settings, signing in,
# or printing private values. This is a partial check, not a test of every tool.
# Missing or broken tools and unreadable settings produce a nonzero exit status;
# settings that are absent or cannot be verified are reported separately.
set -u

failed=false
# Print a status and a plain-language message. Arguments: status, message.
# Output goes to stdout; callers supply messages that contain no private values.
report() { printf '%-16s %s\n' "$1:" "$2"; }

case "$(uname -s)" in
  Darwin) os=macOS ;;
  Linux) os=Linux ;;
  *) report "FAIL" "Only macOS and Ubuntu are supported"; exit 1 ;;
esac
report "OK" "Operating system: $os"

# Check a few programs that can report their version locally. Discard both
# output streams so errors or unexpected version output cannot expose values.
# For the other tools, check presence only: running them could change state.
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

# Look only for signs of configuration, not the contents of credential files.
# Do not invoke sign-in commands: they may contact services or refresh credentials.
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

# Read one named global Git setting, following includes and expanding paths.
# Input: setting name. Output: the value in the shell variable `setting`, not
# stdout. Returns 0 if found, 1 if absent, or 2 if Git could not read it.
# Suppress Git errors too, since they may contain private paths or values.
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
# Check a custom certificate bundle without displaying its path or contents.
# Inputs: a public label and the configured path; an empty path is ignored.
# Prints a status and sets `configured_cert` when a path exists in configuration.
# Sets `failed` if the file is missing or unreadable; readability does not prove
# that the certificates are valid or trusted.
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
check_certificate "SSL_CERT_FILE" "${SSL_CERT_FILE:-}"

# Check the signing key and helper configuration without accessing a key store
# or attempting to sign. Those steps can start agents or require interaction.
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

  # Git may name another custom certificate bundle in its global settings.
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
