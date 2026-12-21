#!/usr/bin/env bash
# Launch each extracted package under a fresh display, bus and disposable home.
set -euo pipefail
version="${1:?expected a version}"
directory="${2:?expected artifact directory}"
bash tool/package/validate_version.sh "$version"
base="$(realpath "$directory")/transcriber-$version-linux-x86_64"
# The Flutter engine loads GLES at runtime. The package dependency generators
# cannot infer this library from ELF imports on a minimal desktop.
rpm -qpR "$base.rpm" | grep -Fx 'libGLESv2.so.2()(64bit)'
dpkg-deb -f "$base.deb" Depends | tr ', ' '\n' | grep -Fx libgles2
rpm -qpR "$base.rpm" | grep -Fx 'libei >= 1.2'
dpkg-deb -f "$base.deb" Depends | tr ', ' '\n' | grep -Fx libei1
rpm -qpR "$base.rpm" | grep -Fx /usr/bin/pkcon
rpm_requires=$(rpm -qpR "$base.rpm")
if [[ "$rpm_requires" == *libaudio_decoder_plugin.so* ]]; then
  echo "RPM requires the bundled audio decoder as a system package." >&2
  exit 1
fi
dpkg-deb -f "$base.deb" Depends | grep -F 'packagekit-tools | packagekit (>= 1.3.4)'
image="$base.AppImage"
test "$("$image" --appimage-updateinformation)" = \
  'gh-releases-zsync|boommasterxd|transcriber|latest|transcriber-*-linux-x86_64.AppImage.zsync'
grep -aFx "Filename: ${image##*/}" "$image.zsync"
grep -aFx "URL: https://github.com/boommasterxd/transcriber/releases/download/v$version/${image##*/}" "$image.zsync"
grep -aFx "SHA-1: $(sha1sum "$image" | cut -d' ' -f1)" "$image.zsync"
python3 - "$image" <<'PY'
import hashlib
import sys
with open(sys.argv[1], 'rb') as image, open(sys.argv[1] + '.blocks', 'rb') as hashes:
    for block in iter(lambda: image.read(131072), b''):
        if hashes.read(32) != hashlib.sha256(block).digest():
            sys.exit('AppImage block digest mismatch')
    if hashes.read(1):
        sys.exit('Unexpected AppImage block digests')
PY
work=$(mktemp -d /tmp/transcriber-launch-XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
clang++ -std=c++17 -Wall -Wextra -Werror tool/package/linux/request_close.cc \
  -lX11 -o "$work/request-close"
editor_flags=$(pkg-config --cflags --libs gtk+-3.0 atspi-2 x11)
read -r -a flags <<<"$editor_flags"
clang++ -std=c++17 -Wall -Wextra -Werror -Ilinux/runner -Idesktop \
  test/linux/editor_focus_test.cc linux/runner/editor*.cc linux/runner/clipboard.cc \
  "${flags[@]}" -o "$work/editor-focus-test"
mkdir -m700 "$work/focus" "$work/focus/run"
env -u AT_SPI_BUS_ADDRESS HOME="$work/focus" XDG_RUNTIME_DIR="$work/focus/run" \
  XDG_CONFIG_HOME="$work/focus/config" XDG_DATA_HOME="$work/focus/data" \
  XDG_CACHE_HOME="$work/focus/cache" NO_AT_BRIDGE=0 GDK_BACKEND=x11 \
  timeout 20 xvfb-run -a dbus-run-session -- bash test/linux/editor_session.sh "$work/editor-focus-test"
echo 'Linux dictation preserved the caret and address, and rejected changed or protected targets.'

verify_wayland_paste() {
  local test_dir="$work/wayland-paste"
  local native="linux/runner"
  local xml="$native/ext-data-control-v1.xml"
  local engine pkg_flags
  local -a paste_flags
  engine=$(realpath build/linux/x64/release/bundle/lib)
  mkdir -m700 "$test_dir"
  pkg_flags=$(pkg-config --cflags --libs gtk+-3.0 wayland-client libei-1.0 x11)
  read -r -a paste_flags <<<"$pkg_flags"
  wayland-scanner client-header "$xml" "$test_dir/ext-data-control-v1.h"
  wayland-scanner private-code "$xml" "$test_dir/ext-data-control-v1.c"
  clang -c "$test_dir/ext-data-control-v1.c" -o "$test_dir/control.o"
  clang++ -std=c++17 -Wall -Werror '-DAPPLICATION_ID="com.transcriber.app"' \
    -I"$native" -Idesktop -Ilinux/flutter/ephemeral -I"$test_dir" \
    test/linux/wayland_paste_test.cc "$native"/{wayland_paste,portal_clipboard,kde_clipboard,portal_pipe}.cc \
    "$native"/{wayland_selection,wayland_copy,gnome_selection}.cc \
    "$test_dir/control.o" -L"$engine" -Wl,-rpath,"$engine" -lflutter_linux_gtk \
    "${paste_flags[@]}" -o "$test_dir/test"
  env -u DISPLAY -u WAYLAND_DISPLAY -u AT_SPI_BUS_ADDRESS \
    -u DBUS_SESSION_BUS_ADDRESS TMPDIR="$test_dir" GSETTINGS_BACKEND=memory \
    timeout 20 "$test_dir/test"
}

verify_wayland_paste
echo 'Wayland dictation rejected stale targets and revoked grants and never retried an uncertain paste.'
cd "$work"
mkdir rpm
(cd rpm && rpm2cpio "$base.rpm" | cpio --extract --make-directories --no-absolute-filenames --quiet)
dpkg-deb --extract "$base.deb" deb
"$base.AppImage" --appimage-extract >/dev/null

for format in deb rpm squashfs-root; do
  test "$(cat "$format/usr/lib/transcriber/package-format")" = "${format/squashfs-root/AppImage}"
done

verify_launch() {
  local platform=$1
  local exe="$PWD/$platform/usr/bin/transcriber"
  local home="$PWD/profile-$platform"
  desktop-file-validate "$platform/usr/share/applications/com.transcriber.app.desktop"
  test -s "$platform/usr/lib/transcriber/data/flutter_assets/NOTICES.Z"
  test -x "$exe"
  if [[ "$platform" == squashfs-root ]]; then
    exe="$PWD/$platform/AppRun"
    test -s "$platform/usr/lib/transcriber/lib/libei.so.1"
    test -s "$platform/usr/share/doc/libei/COPYING"
  fi
  mkdir -m700 "$home" "$home/runtime"
  HOME="$home" XDG_RUNTIME_DIR="$home/runtime" XDG_CONFIG_HOME="$home/config" \
    XDG_CACHE_HOME="$home/cache" XDG_DATA_HOME="$home/data" GDK_BACKEND=x11 \
    LIBGL_ALWAYS_SOFTWARE=1 xvfb-run -a dbus-run-session -- \
      bash -eu -s -- "$exe" "$work/request-close" <<'VERIFY_LAUNCH'
      head -c 32 /dev/urandom | base64 | gnome-keyring-daemon --unlock --components=secrets >/dev/null
      gdbus wait --session --timeout=10 org.freedesktop.secrets
      # A stale session-manager invocation must exit without enabling login.
      entry="$XDG_CONFIG_HOME/autostart/com.transcriber.app.desktop"
      timeout 10 "$1" --autostart
      test ! -e "$entry"
      "$1" &
      pid=$!
      trap "kill $pid 2>/dev/null || true" EXIT
      window=$(timeout 30 xdotool search --sync --onlyvisible --all --pid "$pid" --name "^Transcriber$")
      # The first Flutter frame also appears on startup failure. Wait until
      # the host has actually completed initialization and can accept files.
      until xprop -id "$window" WM_WINDOW_ROLE | grep -q transcriber-main; do
        kill -0 "$pid"
        test "$SECONDS" -lt 50
        sleep .1
      done
      timeout 10 "$1"
      kill -0 "$pid"
      "$2" "$window"
      deadline=$((SECONDS + 15))
      while kill -0 "$pid" 2>/dev/null; do
        test "$SECONDS" -lt "$deadline"
        sleep .05
      done
      wait "$pid"
      trap - EXIT
      test ! -e "$entry"
VERIFY_LAUNCH
  printf '%s started, accepted a second launch and exited cleanly.\n' "$platform"
}

for platform in deb rpm squashfs-root; do
  verify_launch "$platform"
done
