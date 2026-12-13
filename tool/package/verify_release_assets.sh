#!/usr/bin/env bash
set -euo pipefail
version="${1:?usage: verify_release_assets.sh <release-version> <artifact-directory>}"
directory="${2:?missing artifact directory}"
bash "$(dirname "${BASH_SOURCE[0]}")/validate_version.sh" "$version"
cd "$directory"
shopt -s dotglob nullglob
entries=(*)
if [[ ${#entries[@]} -ne 4 ]]; then
  echo 'Expected exactly two release APKs and their checksum files.' >&2
  exit 1
fi

verify_pair() {
  local apk="$1" sums="$2"
  if [[ ! -s "$apk" || ! -f "$apk" || -L "$apk" || ! -s "$sums" || ! -f "$sums" || -L "$sums" ]]; then
    echo "Missing or invalid asset for $apk." >&2
    exit 1
  fi
  sha256sum "$apk" | cmp --silent - "$sums"
}

verify_pair "transcriber-$version-android.apk" SHA256SUMS
verify_pair "transcriber-$version-standard-android.apk" SHA256SUMS-standard
