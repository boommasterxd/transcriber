#!/usr/bin/env bash
set -euo pipefail
apk="${1:?missing APK}"
edition="${2:?missing edition}"
: "${ANDROID_BUILD_TOOLS:?missing Android build tools}"
manifest=$("$ANDROID_BUILD_TOOLS/aapt" dump xmltree "$apk" AndroidManifest.xml)
service=com.transcriber.app.DictationPillService
permission=android.permission.BIND_ACCESSIBILITY_SERVICE
case "$edition" in
  standard) [[ "$manifest" != *"$service"* && "$manifest" != *"$permission"* ]] && exit 0 ;;
  full) [[ "$manifest" == *"$service"* && "$manifest" == *"$permission"* ]] && exit 0 ;;
esac
echo "Unexpected accessibility declaration for $edition" >&2
exit 1
