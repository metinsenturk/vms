# Tailscale Gateway

This Ubuntu Hyper-V VM advertises an exit node and the home subnet
`192.168.1.0/24`. It uses `External Virtual Switch`, MAC `00155DAB0003`, and
Tailscale's default subnet masquerading and firewall management. Reserve its
DHCP address on the router if a stable LAN address is needed. The VM starts
after a host restart if it was previously running.

## First Boot

Run the following from the repository root in an elevated Windows PowerShell
session, with Hyper-V, Vagrant, and the external switch available:

```powershell
.\tasks.ps1 doctor
.\tasks.ps1 tailscale up --no-provision
.\tasks.ps1 tailscale ssh
```

Create a one-off, non-ephemeral [Tailscale auth key](https://console.tailscale.com/admin/settings/keys).
A tagged key is recommended for a server. If device approval is enabled, use a
pre-approved key or approve the device during provisioning. Tag creation and
key generation require suitable tailnet permissions.

Inside the guest SSH session, stage the key in a root-only file on `/run`:

```bash
sudo install -d -m 0700 /run/tailscale-enrollment
sudo bash -c 'umask 077; read -r -s -p "Auth key: " key; printf "\n"; printf "%s" "$key" > /run/tailscale-enrollment/auth-key'
exit
```

Paste the key at the prompt. It will not be echoed or included in shell
history. Do not put keys in the repository, synced folders, command arguments,
or logs. Then, from PowerShell:

```powershell
.\tasks.ps1 tailscale provision
```

The configure provisioner removes the staged file on success or failure. If an
earlier installation step fails before enrollment begins, remove the file with
`sudo rm -f /run/tailscale-enrollment/auth-key` inside the guest, or restage it
before retrying. A consumed or expired one-off key may need replacement. If
device approval is pending, approve it and rerun provisioning; an already
enrolled VM does not need another key.

## Approve And Use Routes

On the [Machines page](https://console.tailscale.com/admin/machines), approve
the device if required, then approve both **Use as exit node** and the
`192.168.1.0/24` subnet route. Existing auto-approvers may handle these steps.
Check that tailnet grants or ACLs permit the intended clients to reach the
subnet and `autogroup:internet`; route approval alone does not grant access.

Each client must select the exit node separately. Linux clients that need the
subnet route may also need `sudo tailscale set --accept-routes`. A client's
**Allow local network access** setting refers to its current local network, not
the home subnet. Overlapping client and home subnets can cause route conflicts.
Exit-node use also changes DNS behavior; review nameservers and their **Use
with exit node** setting in the tailnet DNS settings if needed.

## Verify And Operate

From PowerShell, connect with `.\tasks.ps1 tailscale ssh`. In the guest:

```bash
systemctl is-active tailscaled tailscale-forward-policy
sysctl net.ipv4.ip_forward net.ipv6.conf.all.forwarding
sudo iptables -S FORWARD
sudo ip6tables -S FORWARD
tailscale status
sudo tailscale debug prefs | python3 -c 'import json, sys; print(json.load(sys.stdin)["AdvertiseRoutes"])'
ip route
ip -6 route
```

Confirm the forwarding policies are `DROP` and the advertised routes include
both exit routes and `192.168.1.0/24`. Reprovision once without a key, then
reboot the guest and repeat the checks. From an authorized device outside the
home network, verify its public IPv4 matches the home uplink, DNS resolves,
and a non-Tailscale host on the home subnet is reachable. Test IPv6 separately
if the home uplink supports it, and verify an unauthorized client is denied.
Disable exit-node use on the client after testing.

The installer allows IPv6 router advertisements on the detected IPv4 default
interface while forwarding is enabled. Reprovision if the uplink interface
changes, and check IPv6 connectivity after reboot. Avoid other firewall tools
that overwrite the forwarding policy or Tailscale's rules. Shut down the host,
loss of home internet, or an expired device key makes the gateway unavailable.
Auth-key expiry and device-key expiry are separate; tagged devices normally
have device-key expiry disabled by default. Review the security tradeoff before
disabling expiry for an untagged device.

See Tailscale's [exit-node setup](https://tailscale.com/docs/features/exit-nodes/configure)
and [subnet-router setup](https://tailscale.com/docs/features/subnet-routers/how-to/setup)
for policy and troubleshooting details.