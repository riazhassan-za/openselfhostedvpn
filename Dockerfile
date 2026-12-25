FROM debian:13-slim
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        wireguard-tools openvpn openssl nftables unbound dns-root-data qrencode socat iproute2 procps \
    && rm -rf /var/lib/apt/lists/*
COPY configure.sh docker-entrypoint.sh /opt/vpn/
COPY --chmod=755 vpnctl /usr/local/sbin/vpnctl
ENTRYPOINT ["bash", "/opt/vpn/docker-entrypoint.sh"]
