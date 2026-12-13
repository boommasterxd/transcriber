#!/usr/bin/env bash
set -euo pipefail

pin_sha="${GITLEAKS_PIN_SHA:?A trusted Gitleaks pin revision is required}"
[[ "$pin_sha" =~ ^[a-f0-9]{40}$ ]]
git cat-file -e "${pin_sha}^{commit}"

scratch=$(mktemp -d "${RUNNER_TEMP:-/tmp}/gitleaks-integration.XXXXXX")
trap 'rm -rf -- "$scratch"' EXIT

git show "$pin_sha:.gitleaks-version" > "$scratch/pin.json"
version=$(jq -er '.version | select(test("^[0-9]+\\.[0-9]+\\.[0-9]+$"))' "$scratch/pin.json")
checksum=$(jq -er '.sha256 | select(test("^[a-f0-9]{64}$"))' "$scratch/pin.json")
archive="$scratch/gitleaks.tar.gz"
curl --fail --silent --show-error --location --max-time 60 \
  "https://github.com/gitleaks/gitleaks/releases/download/v${version}/gitleaks_${version}_linux_x64.tar.gz" \
  --output "$archive"
printf '%s  %s\n' "$checksum" "$archive" | sha256sum --check --strict
tar -xzf "$archive" -C "$scratch" gitleaks

mkdir -p "$scratch/test/tool/ci"
cp -- .gitleaks.toml .gitleaksignore "$scratch/"
cp -- test/tool/ci/gitleaks.integration.cjs "$scratch/test/tool/ci/"
cd "$scratch"
TMPDIR="$scratch" GITLEAKS_EXECUTABLE="$scratch/gitleaks" node --test test/tool/ci/gitleaks.integration.cjs
