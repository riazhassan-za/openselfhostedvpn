#!/bin/bash
# Installs a WireGuard and/or OpenVPN server on Debian 12/13.
# Safe to re-run: keys, devices and settings are kept, config files are rewritten.
# Optional environment variables: PROTOCOLS (both, wireguard or openvpn; default both), OPENVPN_PORT (TCP, default 443), WIREGUARD_PORT (UDP, default 51820).
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }

[[ $# -eq 1 && $1 =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]] ||
    die "usage: $0 <public IPv4 address or hostname of this server>"
[[ $EUID -eq 0 ]] || die "run as root"
. /etc/os-release
[[ $ID == debian && ${VERSION_ID:-} =~ ^1[23]$ ]] || die "only Debian 12 and 13 are supported"
[[ -e /proc/sys/net/ipv6 ]] || die "IPv6 is disabled in the kernel; it is needed to stop client IPv6 leaks"

endpoint=$1
src=$(dirname "$(readlink -f "$0")")
dir=/etc/vpnctl

if [[ ! -e $dir/endpoint ]]; then
    [[ ! -e /etc/wireguard/wg0.conf ]] || die "/etc/wireguard/wg0.conf already exists"
    [[ ${PROTOCOLS:-} == wireguard || -z $(ss -Hltn "sport = :${OPENVPN_PORT:-443}") ]] ||
        die "TCP port ${OPENVPN_PORT:-443} is already in use; choose another with OPENVPN_PORT=8443 $0 $1"
    [[ ${PROTOCOLS:-} == openvpn || -z $(ss -Hlun "sport = :${WIREGUARD_PORT:-51820}") ]] ||
        die "UDP port ${WIREGUARD_PORT:-51820} is already in use; choose another with WIREGUARD_PORT=51821 $0 $1"
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
    wireguard-tools openvpn openssl nftables unbound dns-root-data qrencode socat iproute2 procps

umask 077
bash "$src/configure.sh" "$endpoint"

### Forwarding
{
    echo "net.ipv4.ip_forward = 1"
    echo "net.ipv6.conf.all.forwarding = 1"
    # Tunnel interfaces need IPv6 even where the host has turned it off.
    [[ $(</proc/sys/net/ipv6/conf/default/disable_ipv6) == 0 ]] ||
        echo "net.ipv6.conf.default.disable_ipv6 = 0"
    # With forwarding on, the kernel ignores router advertisements unless accept_ra is 2.
    for dev in $(ip -6 route show default | grep -oP 'dev \K\S+' | sort -u); do
        [[ $(<"/proc/sys/net/ipv6/conf/$dev/accept_ra") == 0 ]] ||
            echo "net/ipv6/conf/$dev/accept_ra = 2"
    done
} > /etc/sysctl.d/99-vpnctl.conf
sysctl -q -p /etc/sysctl.d/99-vpnctl.conf

### Start
cat > /etc/systemd/system/vpnctl-firewall.service <<CONF
[Unit]
Description=VPN NAT and isolation rules
After=nftables.service
Before=wg-quick@wg0.service openvpn-server@vpn.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/sbin/nft -f $dir/firewall.nft

[Install]
WantedBy=multi-user.target
CONF
chmod 644 /etc/systemd/system/vpnctl-firewall.service

install -m 755 "$src/vpnctl" /usr/local/sbin/vpnctl
/usr/local/sbin/vpnctl sync
protocols=$(<$dir/protocols)
units=(vpnctl-firewall unbound)
systemctl daemon-reload
if [[ $protocols == openvpn ]]; then systemctl disable --now wg-quick@wg0; else units+=(wg-quick@wg0); fi
if [[ $protocols == wireguard ]]; then systemctl disable --now openvpn-server@vpn; else units+=(openvpn-server@vpn); fi
systemctl enable "${units[@]}"
systemctl restart "${units[@]}"
systemctl is-active --quiet "${units[@]}" || die "a service failed to start; see: systemctl status ${units[*]}"

if command -v ufw >/dev/null && ufw status | grep -q 'Status: active'; then
    echo
    echo "ufw is active and will block the VPN until you run:"
    [[ $protocols == openvpn ]] || echo "  ufw allow $(<$dir/wireguard-port)/udp"
    [[ $protocols == wireguard ]] || echo "  ufw allow $(<$dir/openvpn-port)/tcp"
    for i in wg0 ovpn0; do
        echo "  ufw allow in on $i to any port 53; ufw route allow in on $i"
    done
fi
echo
echo "Done. Add a device with: vpnctl add <person> <device>"
