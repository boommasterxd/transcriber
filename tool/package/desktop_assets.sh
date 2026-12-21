#!/usr/bin/env bash
# Bind each platform's exact artifact set to its own release checksums.
set -euo pipefail
version="${1:?expected a version}"
platform="${2:?expected linux or windows}"
directory="${3:?expected artifact directory}"
operation="${4:-verify}"
bash "$(dirname "${BASH_SOURCE[0]}")/validate_version.sh" "$version"
case "$platform" in
  linux) files=("transcriber-$version-linux-x86_64."{deb,rpm,AppImage,AppImage.zsync,AppImage.blocks}) ;;
  windows) files=("transcriber-$version-windows-x64.exe") ;;
  *) exit 1 ;;
esac
test ! -L "$directory"
cd "$directory"
shopt -s dotglob nullglob
sums="SHA256SUMS-$platform"
for file in "${files[@]}"; do
  if [[ ! -s "$file" || ! -f "$file" || -L "$file" ]]; then
    echo "Missing or invalid desktop asset $file." >&2
    exit 1
  fi
done
if [[ "$operation" == create ]]; then
  (set -o noclobber; sha256sum --binary "${files[@]}" > "$sums")
elif [[ "$operation" != verify ]]; then
  exit 1
fi
entries=(*)
if [[ ${#entries[@]} -ne $((${#files[@]} + 1)) || ! -s "$sums" || ! -f "$sums" || -L "$sums" ]]; then
  echo "Unexpected desktop release set for $platform." >&2
  exit 1
fi
sha256sum --binary "${files[@]}" | cmp --silent - "$sums"
