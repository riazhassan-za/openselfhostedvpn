# Security Policy

This project carries all of a device's internet traffic and holds the keys to
do so, so security reports are taken seriously. Please read the
**Known and accepted weaknesses** section first, as a report restating one of
them tells us nothing new.

## Supported versions

Only the current `main` branch gets fixes.

## Reporting a vulnerability

**Do not open a public issue for a security problem.**

Use GitHub's private vulnerability reporting: go to the **Security** tab and
choose **Report a vulnerability**. If that option is not visible, open a normal
issue saying only that you have a security report and would like a private
channel, **without any details**.

A useful report includes:

- What an attacker can achieve, not just what looks wrong
- Whether it affects the Docker install, the direct install, or both
- Steps to reproduce
- Any preconditions (network position, a valid device profile, server access)

Never include real profiles, QR codes or anything from the `data` folder or
`/etc/vpnctl`: they contain private keys.

This is a spare-time project, so no response time is guaranteed.

## Known and accepted weaknesses

1. **The server keeps every device's private keys**, so that `vpnctl show` can
   display a profile again. Anyone with root on the server can copy them.
2. **Profiles are not password protected.** Whoever holds one can connect until
   it is revoked.
3. **All devices share one OpenVPN `tls-crypt` key.** A revoked device can still
   reach the TLS handshake, but its certificate is refused.
4. **The OpenVPN profile has no kill switch of its own.** See the README for the
   client settings that provide one.
5. **OpenVPN logs the IP addresses that connect.**

## Scope

In scope: the scripts, the generated configuration and the Docker files here.

Out of scope: WireGuard, OpenVPN, Unbound, Docker and the client apps
themselves. Report those upstream.
