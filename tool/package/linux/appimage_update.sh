#!/usr/bin/env bash
# Keep the ELF layout intact. The type-2 runtime finds SquashFS at the ELF end.
set -euo pipefail
image=$1
version=$2
info='gh-releases-zsync|boommasterxd|transcriber|latest|transcriber-*-linux-x86_64.AppImage.zsync'
read -r offset size < <(readelf -SW "$image" | awk '/ \.upd_info / {print $(NF-6),$(NF-5)}')
test "$((16#$size))" -eq 1024
printf '%s\0' "$info" | dd of="$image" bs=1 seek="$((16#$offset))" conv=notrunc status=none
readelf -p .upd_info "$image" | grep -F "$info"
name=$(basename "$image")
url="https://github.com/boommasterxd/transcriber/releases/download/v$version/$name"
zsyncmake -u "$url" -o "$image.zsync" "$image"
# Transcriber verifies reusable blocks independently using SHA-256. The final
# image must also match both the release digest and the checksum list.
python3 - "$image" <<'PY'
import hashlib
import sys
with open(sys.argv[1], 'rb') as image, open(sys.argv[1] + '.blocks', 'wb') as hashes:
    while block := image.read(131072):
        hashes.write(hashlib.sha256(block).digest())
PY
