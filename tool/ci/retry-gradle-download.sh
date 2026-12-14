#!/usr/bin/env bash
# Only wrap unsigned builds and cache warming, never signing or publishing.
set -euo pipefail

log=$(mktemp)
trap 'rm -f -- "$log"' EXIT
if "$@" 2>&1 | tee "$log"; then
  exit 0
else
  status=$?
fi

if ! grep -Eq 'Received status code 429 from server|HTTP/[0-9.]+ 429 ' "$log"; then
  exit "$status"
fi

# Stagger parallel runners so they do not retry at the same instant.
delay=$((90 + RANDOM % 61))
echo "Gradle download rate limited. Retrying once in ${delay}s."
sleep "$delay"
"$@"
