#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
test_dir="$(mktemp -d)"
trap 'rm -rf -- "$test_dir"' EXIT
export test_dir

tailscale() {
  case "$1" in
    status)
      if [[ "${2:-}" == --json ]]; then
        printf '{"BackendState":"%s"}\n' "$MOCK_STATE"
      fi
      ;;
    up)
      printf 'up %s\n' "$*" >> "$test_dir/calls"
      return "${MOCK_UP_RESULT:-0}"
      ;;
    set)
      printf 'set %s\n' "$*" >> "$test_dir/calls"
      ;;
    *) return 1 ;;
  esac
}
export -f tailscale

stat() {
  printf '%s\n' "${MOCK_FILE_MODE:-0:600}"
}
export -f stat

run_configure() {
  sed "s|/run/tailscale-enrollment/auth-key|$test_dir/auth-key|" \
    "$script_dir/../scripts/configure-tailscale.sh" | bash
}

export MOCK_STATE=NeedsLogin
printf '%s\n' 'test-key' > "$test_dir/auth-key"
run_configure
[[ ! -e "$test_dir/auth-key" ]]
grep -q '^up .*--auth-key=file:' "$test_dir/calls"
grep -q '^set .*--advertise-exit-node --advertise-routes=192.168.1.0/24' "$test_dir/calls"

rm -f "$test_dir/calls"
export MOCK_STATE=Running
run_configure
! grep -q '^up ' "$test_dir/calls"
grep -q '^set ' "$test_dir/calls"

rm -f "$test_dir/calls"
export MOCK_STATE=NeedsLogin MOCK_UP_RESULT=1
printf '%s\n' 'test-key' > "$test_dir/auth-key"
if run_configure; then
  printf '%s\n' 'Expected failed enrollment to fail provisioning.' >&2
  exit 1
fi
[[ ! -e "$test_dir/auth-key" ]]
! grep -q '^set ' "$test_dir/calls"
unset MOCK_UP_RESULT

rm -f "$test_dir/calls"
export MOCK_STATE=NeedsLogin MOCK_FILE_MODE=0:644
printf '%s\n' 'test-key' > "$test_dir/auth-key"
if run_configure; then
  printf '%s\n' 'Expected an insecure key file to fail provisioning.' >&2
  exit 1
fi
[[ ! -e "$test_dir/auth-key" && ! -e "$test_dir/calls" ]]
unset MOCK_FILE_MODE

if run_configure; then
  printf '%s\n' 'Expected a missing key to fail provisioning.' >&2
  exit 1
fi
[[ ! -e "$test_dir/calls" ]]

export MOCK_STATE=NeedsMachineAuth
if run_configure; then
  printf '%s\n' 'Expected pending device approval to fail provisioning.' >&2
  exit 1
fi
[[ ! -e "$test_dir/calls" ]]

printf '%s\n' 'Tailscale enrollment tests passed.'