#!/usr/bin/env bash
set -euo pipefail

# Give each check a process group so cancellation reaches its child processes.
set -m
declare -A checks=()
result=0

trap '
  for pid in "${!checks[@]}"; do
    kill -TERM -- "-$pid" 2>/dev/null || true
  done
  wait
' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

start_check() {
  local name=$1
  shift
  "$@" &
  checks[$!]=$name
}

wait_for_checks() {
  local pid status
  for pid in "${!checks[@]}"; do
    status=0
    wait "$pid" || status=$?
    printf '\n%s exited with status %d\n' "${checks[$pid]}" "$status"
    unset 'checks[$pid]'
    if (( status != 0 )); then result=1; fi
  done
}

case "${1:-}" in
  dart)
    start_check thresholds dart run tool/quality/check_code_quality.dart \
      --metrics "$RUNNER_TEMP/code-quality/metrics.json"
    start_check unused-code dart run dart_code_linter:metrics check-unused-code \
      lib test tool --analyze-private-members
    # Only share the cached linter executable after a successful metrics run.
    if [[ ${METRICS_OUTCOME:-} != success ]]; then wait_for_checks; fi
    start_check unused-files dart run dart_code_linter:metrics check-unused-files lib test tool
    ;;
  android)
    start_check detekt bash tool/quality/check_kotlin_quality.sh
    cd android
    # A fresh CI checkout has no incremental Kotlin history to reuse.
    start_check native-tests ./gradlew -Pkotlin.incremental=false \
      -Pkotlin.compiler.execution.strategy=in-process \
      :app:verifyAuditedAndroidDependencies :app:testDebugUnitTest
    ;;
  *)
    echo 'Expected dart or android.' >&2
    exit 64
    ;;
esac
wait_for_checks
exit "$result"
