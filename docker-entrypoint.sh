#!/bin/bash
# Container start-up: does what install.sh and systemd do on a normal host.
set -euo pipefail

if [[ ! ${VPN_HOST:-} =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]]; then
    echo "error: set VPN_HOST to the server's public IPv4 address or hostname" >&2
    exit 1
fi

bash /opt/vpn/configure.sh "$VPN_HOST"

# Only /etc/vpnctl is kept when the container is recreated, so rebuild the OpenVPN allow list.
rm -f /etc/openvpn/server/ccd/*
for cn in /etc/vpnctl/clients/*/*/cn; do
    [[ -e $cn ]] || continue
    install -m 644 /dev/null "/etc/openvpn/server/ccd/$(<"$cn")"
done

nft -f /etc/vpnctl/firewall.nft
vpnctl sync
protocols=$(</etc/vpnctl/protocols)
[[ $protocols == openvpn ]] || wg-quick up wg0

rm -rf /run/openvpn-server
mkdir -p /run/openvpn-server
/usr/libexec/unbound-helper root_trust_anchor_update

# If either service dies, exit so that Docker restarts the container.
trap 'kill $(jobs -p); wait; exit 0' TERM INT
unbound -d &
if [[ $protocols != wireguard ]]; then
    openvpn --config /etc/openvpn/server/vpn.conf \
        --status /run/openvpn-server/status-vpn.log --status-version 2 &
fi
wait -n || true
echo "error: a VPN service stopped" >&2
exit 1
