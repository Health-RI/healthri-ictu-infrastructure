# Test host: systemd + Podman 5.x (.build units need 5.2+). Podman is installed
# with its recommended packages (netavark's nftables, aardvark-dns, ...), as on
# a normal host.
FROM docker.io/library/ubuntu:26.04
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      systemd systemd-sysv dbus dbus-user-session python3 sudo acl git ca-certificates curl iproute2 \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y podman uidmap passt \
 && apt-get clean && rm -rf /var/lib/apt/lists/*
CMD ["/sbin/init"]
