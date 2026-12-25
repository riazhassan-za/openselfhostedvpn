# OpenSelfHostedVPN for Debian

**A self-hosted VPN server for Debian 12 and 13.** Run WireGuard, OpenVPN or
both on your own VPS, with Docker or without, and connect from Windows and
Android using the official apps.

[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![Platform: Debian 12 | 13](https://img.shields.io/badge/platform-Debian%2012%20%7C%2013-A81D33.svg)](#2a-install-with-docker)

WireGuard is the fast one for everyday use. OpenVPN runs over TCP 443, which
gets through networks that block WireGuard. Everything is managed from the
server's command line: add a device, scan the QR code, and revoke it when a
phone is lost.

**What it does not do:** you are the only users of the server's address, and
the hosting provider knows who rents it, so this gives privacy from your ISP and
public Wi-Fi, not anonymity.

## Quick start

On a Debian 12 or 13 server with [Docker installed](#2a-install-with-docker), as root:

    apt-get install -y git
    git clone https://github.com/riazhassan-za/openselfhostedvpn.git /opt/vpn
    cd /opt/vpn
    echo "VPN_HOST=YOUR_IP" > .env        # the server's public IPv4 address or hostname
    docker compose up -d --build
    docker compose exec vpn vpnctl add me phone

Allow UDP 51820 and TCP 443 in your VPS provider's firewall, if it has one. Then scan the QR code
with the WireGuard app on your phone and turn the tunnel on.

If 443 is already in use, or you only want one protocol, add that to `.env` before running
`docker compose up`. See [How to set them](#how-to-set-them).

## Contents

1. [Choose protocols and ports](#1-choose-protocols-and-ports)
2. Install the server: [with Docker](#2a-install-with-docker) or [directly on Debian](#2b-install-directly-on-debian)
3. [Add devices](#3-add-devices)
4. Connect from [Windows](#4-connect-from-windows) or [Android](#5-connect-from-android)

## 1. Choose protocols and ports

Decide these before you install. All of them are optional: with none set, you get both protocols on
the default ports.

| Setting | Default | Values |
|---|---|---|
| `PROTOCOLS` | `both` | `both`, `wireguard` or `openvpn` |
| `WIREGUARD_PORT` | 51820 (UDP) | any free port |
| `OPENVPN_PORT` | 443 (TCP) | any free port |

A protocol that is off doesn't run or use its port. You can switch at any time: every device always
gets a profile for both protocols, so turning one on later doesn't mean setting devices up again.

The client profiles contain the right ports automatically. 443 is the
default for OpenVPN because restrictive networks (hotels, offices) usually allow it. If the server
also hosts an HTTPS website, use another port such as 8443; some networks will block it.

Open the port of each protocol you use in your VPS provider's firewall, if it has one.

Below, `vpn.example.com` is your server. Use a hostname if you have one, otherwise the public IPv4
address. With a hostname you can move to another server later without changing the profiles' address.

### How to set them

**With Docker**, put them in a file called `.env` in `/opt/vpn`, next to `docker-compose.yml`, one per
line. Create it after `git clone` and **before** `docker compose up`. For example, with `nano .env`:

    VPN_HOST=vpn.example.com
    PROTOCOLS=both
    WIREGUARD_PORT=51820
    OPENVPN_PORT=8443

Only `VPN_HOST` is required. Leave out any other line to use its default.

**Without Docker**, there is no `.env` file. Put them in front of the install command, on the same line:

    PROTOCOLS=both OPENVPN_PORT=8443 bash install.sh vpn.example.com

The installer remembers them, so you only need to give them again to change them.

### Changing them later

- **Docker:** edit `.env`, then run `docker compose up -d` in `/opt/vpn`. Editing the file does nothing
  until you run that, and `docker compose restart` is not enough.
- **Without Docker:** run the install command again with the new value.

Your keys and devices are kept. If you changed a port, open it in the firewall and import the profiles
again on each device.

## 2a. Install with Docker

Install Docker from its official repository, as root on the server:

    apt-get update
    apt-get install -y ca-certificates curl
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
    . /etc/os-release
    echo "deb [signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $VERSION_CODENAME stable" > /etc/apt/sources.list.d/docker.list
    apt-get update
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

Then download and start the VPN server:

    apt-get install -y git nano
    git clone https://github.com/riazhassan-za/openselfhostedvpn.git /opt/vpn
    cd /opt/vpn
    nano .env                             # add VPN_HOST and any other settings, see section 1
    docker compose up -d --build
    docker compose logs                   # check for errors

It starts again by itself after a reboot. Keys and profiles are in `/opt/vpn/data`.

- **Update:** `git pull && docker compose build --pull --no-cache && docker compose up -d`.
- **ufw:** ports published by Docker bypass ufw, so no ufw rules are needed.

## 2b. Install directly on Debian

As root on the server:

    apt-get install -y git
    git clone https://github.com/riazhassan-za/openselfhostedvpn.git
    cd openselfhostedvpn
    bash install.sh vpn.example.com

    # or with settings, for example:
    PROTOCOLS=wireguard bash install.sh vpn.example.com
    OPENVPN_PORT=8443 bash install.sh vpn.example.com

Keys and profiles are in `/etc/vpnctl`. Re-running the installer is safe: keys, devices and settings
are kept. To change a setting, re-run it with the new value, for example `PROTOCOLS=both`.
Keep the server patched, for example with `apt install unattended-upgrades`.

## 3. Add devices

With Docker, run these in `/opt/vpn` and put `docker compose exec vpn` in front, for example
`docker compose exec vpn vpnctl list`.

    vpnctl add alice phone       # create, and show a QR code
    vpnctl show alice phone      # show it again
    vpnctl list                  # who is connected (OpenVPN status lags by up to a minute)
    vpnctl revoke alice phone    # cut off one device
    vpnctl revoke alice          # cut off everything alice has

Add each phone or PC separately; two devices sharing one profile break each other's connection.
Limit: 253 devices.

Each device gets a WireGuard profile (`.conf`) and an OpenVPN profile (`.ovpn`); only those for
protocols that are on will connect. To copy them to your PC:

    # Docker
    scp "root@vpn.example.com:/opt/vpn/data/clients/alice/laptop/alice-laptop.*" .

    # Direct install
    scp "root@vpn.example.com:/etc/vpnctl/clients/alice/laptop/alice-laptop.*" .

Profiles contain private keys: anyone holding one can connect, so send them over a secure channel.
After changing the server's address or a port, import the profiles again on each device.

### Check which protocols are on

    docker compose exec vpn cat /etc/vpnctl/protocols     # Docker, in /opt/vpn
    cat /etc/vpnctl/protocols                             # direct install

This prints `both`, `wireguard` or `openvpn`. With Docker, `docker compose ps` also shows the ports
in use: `udp` is WireGuard and `tcp` is OpenVPN.

In `vpnctl list`, `off` means the protocol is turned off, and `-` means it is on but that device
isn't connected. To change it, see [Changing them later](#changing-them-later).

## 4. Connect from Windows

**WireGuard (use this first, if it's on)**

1. Install [WireGuard](https://www.wireguard.com/install/).
2. Click **Import tunnel(s) from file** and choose the `.conf` file.
3. Click **Activate**.

Click **Edit** and keep **Block untunneled traffic (kill-switch)** ticked, so nothing leaks if the
tunnel drops.

**OpenVPN (if WireGuard is blocked or off)**

1. Install [OpenVPN Connect](https://openvpn.net/client/).
2. Choose **Upload File** and select the `.ovpn` file.
3. Click **Connect**.

The profile itself has no kill switch; look for one in the app's settings.

## 5. Connect from Android

**WireGuard (use this first, if it's on)**

1. Install WireGuard from Google Play.
2. Tap **+**, then **Scan from QR code**, and scan the code from `vpnctl add` or `vpnctl show`.
3. Give it a name and turn it on.

**OpenVPN (if WireGuard is blocked or off)**

1. Install OpenVPN Connect from Google Play.
2. Copy the `.ovpn` file to the phone, choose **Upload File** and select it.
3. Tap **Connect**.

To block traffic when the tunnel drops, open Android's VPN settings, tap the gear next to the app,
and turn on **Always-on VPN** and **Block connections without VPN**.

## Check that it works

While connected, open a "what is my IP" site. It should show the server's address.

If it doesn't connect, check the provider's firewall first, then the server:

    docker compose logs                                   # Docker
    systemctl status wg-quick@wg0 openvpn-server@vpn      # direct install (a protocol that is off shows as inactive)

## Good to know

- All IPv4, IPv6 and DNS traffic goes through the server. DNS is resolved on the server itself.
- Devices can't reach each other or the server's private network.
- Browsing and DNS queries are not logged. OpenVPN writes connecting IP addresses to its log.
- All traffic exits from the server's address, so abuse complaints about any user go to whoever rents it.
- Back up `/opt/vpn/data` (Docker) or `/etc/vpnctl` (direct install) somewhere safe: it holds all keys.
- Certificates expire 10 years after they are issued.

## Donate

Tired of being ripped off for basic software that should be free? Send
donations to help fund ad-free/subs-free software for great justice.

Send Bitcoin:

[`bc1qxq4n6x3safp6wglz76gdy93zhpfcw9af29cv3g`](bitcoin:bc1qxq4n6x3safp6wglz76gdy93zhpfcw9af29cv3g)

## Contributing

Bug reports and patches welcome.

Found a security problem? Please read [SECURITY.md](SECURITY.md) and report it
privately rather than opening a public issue.

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).

This is an independent project, not affiliated with or endorsed by OpenVPN Inc.
or the WireGuard project. OpenVPN is a registered trademark of OpenVPN Inc.
WireGuard is a registered trademark of Jason A. Donenfeld.
