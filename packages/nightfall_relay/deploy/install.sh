#!/bin/sh
# Installs or updates the relay on this Raspberry Pi (or any Linux with systemd).
#   sudo ./install.sh
#   sudo ./install.sh remove
set -eu
cd "$(dirname "$0")"

bin=/usr/local/bin/nightfall-relay
unit=/etc/systemd/system/nightfall-relay.service
settings=/etc/default/nightfall-relay

if [ "$(id -u)" != 0 ]; then
  echo "Run it with sudo: sudo ./install.sh" >&2
  exit 1
fi

if [ "${1:-}" = remove ]; then
  systemctl disable --now nightfall-relay || true
  rm -f "$bin" "$unit" "$settings"
  systemctl daemon-reload
  echo "Removed."
  exit 0
fi

# A 64-bit kernel often runs a 32-bit system on a Pi: ask the system, not the kernel.
kernel=$(uname -m)
system=$(dpkg --print-architecture 2>/dev/null || true)
case "${system:-$kernel}" in
  arm64 | aarch64) arch=arm64 ;;
  amd64 | x86_64) arch=x64 ;;
  armhf | armv7l | armv8l) arch=arm ;;
  *) arch= ;;
esac
if [ -z "$arch" ] || [ "$kernel" = armv6l ]; then
  echo "This machine ($kernel ${system}) is not supported. It takes a Raspberry Pi 2 or newer." >&2
  exit 1
fi

# next to the old one, then swapped: works while the old one is running
install -m 755 "nightfall-relay-$arch" "$bin.new"
mv -f "$bin.new" "$bin"
install -m 644 nightfall-relay.service "$unit"
[ -e "$settings" ] || install -m 644 nightfall-relay.env "$settings"
systemctl daemon-reload
systemctl enable nightfall-relay
systemctl restart nightfall-relay

sleep 2
if systemctl is-active --quiet nightfall-relay; then
  echo "The relay is running, and starts with the machine. Its log: journalctl -u nightfall-relay"
  grep -E '^(HOST|PORT)=' "$settings"
else
  journalctl -u nightfall-relay -n 20 --no-pager >&2 || true
  echo "The relay does not start; the reason is above." >&2
  exit 1
fi
