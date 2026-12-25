#!/bin/bash
# Creates the keys (once) and writes the WireGuard, OpenVPN, DNS and firewall config.
# Shared by install.sh and docker-entrypoint.sh; not meant to be run by hand.
set -euo pipefail

endpoint=$1
dir=/etc/vpnctl
ovpn=/etc/openvpn/server

umask 077
mkdir -p $dir/clients $dir/pki
echo "$endpoint" > $dir/endpoint

### Settings: as requested, else as last time, else the default
save_setting() { # <file> <requested> <default> <allowed pattern>
    local value=$2
    [[ -n $value || ! -s $dir/$1 ]] || value=$(<"$dir/$1")
    value=${value:-$3}
    if [[ ! $value =~ ^($4)$ ]]; then
        echo "error: invalid $1 '$value'" >&2
        exit 1
    fi
    echo "$value" > "$dir/$1"
}
port='[1-9][0-9]{0,3}|[1-5][0-9]{4}|6[0-4][0-9]{3}|65[0-4][0-9]{2}|655[0-2][0-9]|6553[0-5]'
save_setting protocols "${PROTOCOLS:-}" both 'both|wireguard|openvpn'
save_setting openvpn-port "${OPENVPN_PORT:-}" 443 "$port"
save_setting wireguard-port "${WIREGUARD_PORT:-}" 51820 "$port"

### Keys (generated once, for both protocols so that either can be turned on later)
[[ -s $dir/wg.key ]] || wg genkey > $dir/wg.key
[[ -s $dir/pki/tls-crypt.key ]] || openvpn --genkey tls-crypt $dir/pki/tls-crypt.key
if [[ ! -s $dir/pki/server.crt ]]; then
    ec=(-newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes)
    openssl req -x509 "${ec[@]}" -days 3650 -subj "/CN=vpnctl CA" \
        -addext "keyUsage=critical,keyCertSign,cRLSign" \
        -keyout $dir/pki/ca.key -out $dir/pki/ca.crt
    openssl req "${ec[@]}" -subj "/CN=vpnctl-server" -keyout $dir/pki/server.key |
        openssl x509 -req -days 3650 -CA $dir/pki/ca.crt -CAkey $dir/pki/ca.key \
            -extfile <(printf 'basicConstraints=CA:FALSE\nkeyUsage=digitalSignature\nextendedKeyUsage=serverAuth\n') \
            -out $dir/pki/server.crt
fi

### WireGuard (vpnctl appends the devices to this to make wg0.conf)
cat > $dir/wg-server.conf <<CONF
[Interface]
PrivateKey = $(<$dir/wg.key)
Address = 10.66.0.1/24, fd66:66:66::1/64
ListenPort = $(<$dir/wireguard-port)
CONF

### OpenVPN
# ccd-exclusive: only certificates with a file in ccd/ may connect. Revoking deletes the file.
mkdir -p $ovpn/ccd
chmod 755 $ovpn $ovpn/ccd
cat > $ovpn/vpn.conf <<CONF
port $(<$dir/openvpn-port)
proto tcp-server
dev ovpn0
dev-type tun
topology subnet
server 10.77.0.0 255.255.255.0
server-ipv6 fd77:77:77::/64

ca $dir/pki/ca.crt
cert $dir/pki/server.crt
key $dir/pki/server.key
tls-crypt $dir/pki/tls-crypt.key
dh none
tls-version-min 1.2
data-ciphers AES-256-GCM:CHACHA20-POLY1305
remote-cert-tls client
client-config-dir $ovpn/ccd
ccd-exclusive

push "redirect-gateway def1 ipv6"
push "dhcp-option DNS 10.77.0.1"
push "block-outside-dns"

user nobody
group nogroup
persist-key
persist-tun
keepalive 10 60
management /run/openvpn-server/mgmt.sock unix
verb 1
CONF

### DNS resolver, reachable only from the tunnels
cat > /etc/unbound/unbound.conf.d/vpnctl.conf <<CONF
server:
    interface: 10.66.0.1
    interface: 10.77.0.1
    ip-freebind: yes
    access-control: 10.66.0.0/24 allow
    access-control: 10.77.0.0/24 allow
CONF
chmod 644 /etc/unbound/unbound.conf.d/vpnctl.conf

### Firewall: own table only, other rules on the host are left alone
cat > $dir/firewall.nft <<'CONF'
table inet vpnctl
delete table inet vpnctl
table inet vpnctl {
    chain forward {
        type filter hook forward priority filter; policy accept;
        # Devices cannot reach each other, or be reached from outside.
        oifname { "wg0", "ovpn0" } ct state established,related accept
        oifname { "wg0", "ovpn0" } drop
        # Devices cannot reach the host's private network or cloud metadata service.
        iifname { "wg0", "ovpn0" } ip daddr { 10.0.0.0/8, 100.64.0.0/10, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16 } drop
        iifname { "wg0", "ovpn0" } ip6 daddr { fc00::/7, fe80::/10 } drop
    }
    chain postrouting {
        type nat hook postrouting priority srcnat; policy accept;
        ip saddr { 10.66.0.0/24, 10.77.0.0/24 } oifname != { "wg0", "ovpn0" } masquerade
        ip6 saddr { fd66:66:66::/64, fd77:77:77::/64 } oifname != { "wg0", "ovpn0" } masquerade
    }
}
CONF
