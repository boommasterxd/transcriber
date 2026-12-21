#!/usr/bin/env bash
set -euo pipefail

missing=()
for package in "$@"; do
  if [[ $(dpkg-query --show --showformat='${db:Status-Status}' -- "$package" 2>/dev/null) != installed ]]; then
    missing+=("$package")
  fi
done

if (( ${#missing[@]} )); then
  printf 'Missing APT packages: %s\n' "${missing[*]}"
  sudo apt-get -o Acquire::Retries=2 update
  sudo env DEBIAN_FRONTEND=noninteractive apt-get -o Acquire::Retries=2 \
    install --yes --no-install-recommends "${missing[@]}"
fi
