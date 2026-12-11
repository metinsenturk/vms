#!/usr/bin/env bash
set -euo pipefail

key_file=/run/tailscale-enrollment/auth-key
trap 'rm -f -- "$key_file"' EXIT

backend_state="$(tailscale status --json | python3 -c \
  'import json, sys; print(json.load(sys.stdin)["BackendState"])')"

if [[ "$backend_state" == Stopped ]]; then
  timeout 2m tailscale up
  backend_state="$(tailscale status --json | python3 -c \
    'import json, sys; print(json.load(sys.stdin)["BackendState"])')"
fi

if [[ "$backend_state" == NeedsMachineAuth ]]; then
  printf '%s\n' 'Approve this device in the Tailscale admin console and rerun provisioning.' >&2
  exit 1
fi

if [[ "$backend_state" != Running && "$backend_state" != NeedsLogin ]]; then
  printf 'Tailscale state is %s; wait for startup and rerun provisioning.\n' \
    "$backend_state" >&2
  exit 1
fi

if [[ "$backend_state" != Running ]]; then
  if [[ ! -s "$key_file" ]]; then
    printf 'Tailscale state is %s; stage a new auth key at %s.\n' \
      "$backend_state" "$key_file" >&2
    exit 1
  fi

  if [[ "$(stat -c '%u:%a' "$key_file")" != '0:600' ]]; then
    printf 'Auth key must be owned by root with mode 0600: %s\n' "$key_file" >&2
    exit 1
  fi

  tailscale up --auth-key="file:$key_file" --timeout=2m \
    --advertise-exit-node --advertise-routes=192.168.1.0/24
fi

tailscale set --advertise-exit-node --advertise-routes=192.168.1.0/24
tailscale status --self