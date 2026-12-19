#!/usr/bin/env bash
# Only run inside verify.sh's disposable X11 display and session bus.
set -euo pipefail
export GIO_USE_VFS=local GSETTINGS_BACKEND=memory

# Fedora normally activates these services through the user's systemd
# session, which is intentionally unavailable on this private bus.
/usr/libexec/at-spi-bus-launcher --launch-immediately &
launcher=$!
trap 'kill "$launcher" ${registry:-} 2>/dev/null || true' EXIT
gdbus wait --session --timeout=5 org.a11y.Bus
reply=$(gdbus call --session --dest org.a11y.Bus --object-path /org/a11y/bus \
  --method org.a11y.Bus.GetAddress)
address=$(cut -d"'" -f2 <<<"$reply")
[[ $address == unix:* ]]
export AT_SPI_BUS_ADDRESS="$address"
DBUS_SESSION_BUS_ADDRESS="$address" /usr/libexec/at-spi2-registryd &
registry=$!
gdbus wait --address "$address" --timeout=5 org.a11y.atspi.Registry
"$1"
