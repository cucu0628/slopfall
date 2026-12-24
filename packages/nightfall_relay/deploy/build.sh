#!/bin/sh
# Builds the bundle for the Raspberry Pi: build/nightfall-relay.tar.gz
set -eu
cd "$(dirname "$0")/.."
out=build/nightfall-relay
rm -rf "$out" "$out.tar.gz"
mkdir -p "$out"
dart pub get >/dev/null
for arch in arm64 arm x64; do
  dart compile exe bin/nightfall_relay.dart --target-os linux --target-arch "$arch" -o "$out/nightfall-relay-$arch"
done
cp deploy/install.sh deploy/nightfall-relay.service deploy/nightfall-relay.env "$out/"
chmod +x "$out/install.sh"
tar -C build --owner=0 --group=0 -czf "$out.tar.gz" nightfall-relay
ls -lh "$out.tar.gz"
