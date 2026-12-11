#!/usr/bin/env bash
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

apt-get update
apt-get install -y ca-certificates curl iproute2 iptables python3

install -d -m 0755 /usr/share/keyrings
curl -fsSL https://pkgs.tailscale.com/stable/ubuntu/jammy.noarmor.gpg \
  -o /usr/share/keyrings/tailscale-archive-keyring.gpg
chmod 0644 /usr/share/keyrings/tailscale-archive-keyring.gpg
printf '%s\n' \
  'deb [signed-by=/usr/share/keyrings/tailscale-archive-keyring.gpg] https://pkgs.tailscale.com/stable/ubuntu jammy main' \
  > /etc/apt/sources.list.d/tailscale.list
apt-get update
apt-get install -y tailscale

cat > /etc/systemd/system/tailscale-forward-policy.service <<'EOF'
[Unit]
Description=Default deny for forwarded traffic
DefaultDependencies=no
After=systemd-modules-load.service
Before=network-pre.target tailscaled.service
Wants=network-pre.target

[Service]
Type=oneshot
ExecStart=/usr/sbin/iptables -P FORWARD DROP
ExecStart=/usr/sbin/ip6tables -P FORWARD DROP
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable tailscale-forward-policy.service
systemctl restart tailscale-forward-policy.service

uplink="$(ip -4 route show default | awk 'NR == 1 {print $5}')"
if [[ -z "$uplink" || ! -d "/proc/sys/net/ipv6/conf/$uplink" ]]; then
  printf '%s\n' 'Cannot determine the IPv4 default-route interface for IPv6 configuration.' >&2
  exit 1
fi

cat > /etc/sysctl.d/99-tailscale-router.conf <<EOF
net.ipv4.ip_forward = 1
net.ipv6.conf.all.forwarding = 1
net.ipv6.conf.$uplink.accept_ra = 2
EOF
sysctl -p /etc/sysctl.d/99-tailscale-router.conf
systemctl enable --now tailscaled