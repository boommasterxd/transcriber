#!/usr/bin/env bash
set -euo pipefail

fail() {
  printf '%s\n' "$*" >&2
  exit 1
}

case "${1:-}" in
  flutter | dart) sdk_command=$1; shift ;;
  *) fail 'Usage: bash tool/sdk/run.sh {flutter|dart} [arguments...]' ;;
esac

command -v jq >/dev/null || fail 'jq is required to read the Flutter version pin.'
script=$(realpath -e -- "${BASH_SOURCE[0]}")
project=$(dirname -- "$(dirname -- "$(dirname -- "$script")")")
pin=$(jq -er '.flutter | select(test("^[0-9]+\\.[0-9]+\\.[0-9]+$"))' "$project/.fvmrc") ||
  fail 'Expected an exact Flutter version in .fvmrc.'

fvm_sdk="$project/.fvm/flutter_sdk"
if [[ -e "$fvm_sdk" || -L "$fvm_sdk" ]]; then
  sdk=$fvm_sdk
elif [[ -n ${FLUTTER_ROOT:-} ]]; then
  sdk=$FLUTTER_ROOT
else
  flutter=$(type -P flutter) ||
    fail "Flutter $pin is required. Set FLUTTER_ROOT, configure FVM, or add its SDK to PATH."
  flutter=$(realpath -e -- "$flutter") || fail 'Could not resolve Flutter from PATH.'
  sdk=$(dirname -- "$(dirname -- "$flutter")")
fi

sdk=$(realpath -e -- "$sdk") || fail 'The selected Flutter SDK directory is unavailable.'
[[ -x "$sdk/bin/flutter" && -x "$sdk/bin/dart" ]] ||
  fail 'The selected SDK must provide bin/flutter and bin/dart. Set FLUTTER_ROOT to its root.'
export FLUTTER_ROOT="$sdk"
export PATH="$sdk/bin:$PATH"

version_info=$("$sdk/bin/flutter" --version --machine) ||
  fail 'Could not read the selected Flutter SDK version.'
actual=$(jq -er '.frameworkVersion | strings' <<<"$version_info") ||
  fail 'The selected Flutter SDK did not report a framework version.'
[[ "$actual" == "$pin" ]] ||
  fail "Flutter $actual selected, but .fvmrc requires $pin. Select the matching SDK."

exec "$sdk/bin/$sdk_command" "$@"
