#!/usr/bin/env bash
# Package the same release bundle for dpkg, RPM and a type-2 AppImage.
set -euo pipefail

version="${1:?expected a release version}"
output="${2:?expected an output directory}"
bash tool/package/validate_version.sh "$version"
bundle=build/linux/x64/release/bundle
id=com.transcriber.app
tools=tool/package/linux
# RPM's brp-strip silently skips files when the file utility is missing.
command -v file >/dev/null
desktop-file-validate "linux/$id.desktop"
test -x "$bundle/transcriber"
test -s "$bundle/data/flutter_assets/AssetManifest.bin"
for asset in Geist-Regular.ttf Geist-Medium.ttf Geist-SemiBold.ttf Geist-Bold.ttf LICENSE.txt; do
  cmp "assets/fonts/geist/$asset" "$bundle/data/flutter_assets/assets/fonts/geist/$asset"
done
test -s "$bundle/lib/libapp.so"
test -s "$bundle/lib/libsqlite3.so"
test ! -e "$bundle/lib/libdartjni.so"
test -z "$(find "$bundle" -type l -print -quit)"
for object in "$bundle/transcriber" "$bundle"/lib/*.so; do
  paths=$(readelf -d "$object" | awk '/\((RPATH|RUNPATH)\)/ {print $NF}')
  case "$paths" in
    ''|"[\$ORIGIN]"|"[\$ORIGIN/lib]") ;;
    *) echo 'Unexpected native library search path.' >&2; exit 1 ;;
  esac
done
mkdir -p "$output"
output=$(realpath "$output")
name="$output/transcriber-$version-linux-x86_64"
# SemVer prereleases must upgrade to the corresponding final version.
package_version=${version/-/\~}
work=$(mktemp -d /tmp/transcriber-packages-XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
stage="$work/stage"
usr="$stage/usr"
app="$usr/lib/transcriber"
mkdir -p "$app" "$usr/bin"
cp -a "$bundle/." "$app/"
ln -s ../lib/transcriber/transcriber "$usr/bin/transcriber"
install -Dm644 "linux/$id.desktop" "$usr/share/applications/$id.desktop"
install -Dm644 assets/images/launcher/blue.png "$usr/share/pixmaps/$id.png"
install -Dm644 LICENSE "$usr/share/doc/transcriber/copyright"

echo rpm > "$app/package-format"
export TRANSCRIBER_STAGE="$stage"
rpmbuild -bb --define "_topdir $work/rpm" --define "_tmppath $work" \
  --define "app_version $package_version" "$tools/transcriber.spec"
rpm="$work/rpm/RPMS/x86_64/transcriber-$package_version-1.x86_64.rpm"
test "$(rpm -qp --qf '%{NAME} %{VERSION} %{ARCH}' "$rpm")" = "transcriber $package_version x86_64"
install -m644 "$rpm" "$name.rpm"

echo deb > "$app/package-format"
mkdir "$stage/DEBIAN"
{
  printf 'Version: %s-1\n' "$package_version"
  printf 'Installed-Size: %s\n' "$(du -sk "$usr" | cut -f1)"
  cat "$tools/debian-control"
} > "$stage/DEBIAN/control"
dpkg-deb --root-owner-group -Zxz -z6 --build "$stage" "$name.deb"
test "$(dpkg-deb -f "$name.deb" Version)" = "$package_version-1"
test "$(dpkg-deb -f "$name.deb" Architecture)" = amd64
unlink "$stage/DEBIAN/control"
rmdir "$stage/DEBIAN"

# Pin the runtime independently from the local squashfs builder.
runtime="$work/runtime"
curl --proto '=https' --proto-redir '=https' -fsSL --retry 2 --max-time 120 \
  https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64 \
  -o "$runtime"
printf '2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d  %s\n' \
  "$runtime" | sha256sum --strict -c -
echo AppImage > "$app/package-format"
install -m755 "$tools/AppRun" "$stage/AppRun"
# A desktop can run X11 without libei installed. The AppImage needs its own
# sender library even when the optional Wayland grant is never requested.
ei="$(pkg-config --variable=libdir libei-1.0)/libei.so.1"
license=/usr/share/doc/libei1/copyright
if [[ ! -s "$license" ]]; then license=/usr/share/licenses/libei/COPYING; fi
test -s "$license"
install -Dm644 "$license" "$usr/share/doc/libei/COPYING"
install -Dm644 "$ei" "$app/lib/libei.so.1"
ln -s "usr/share/applications/$id.desktop" "$stage/$id.desktop"
ln -s "usr/share/pixmaps/$id.png" "$stage/$id.png"
ln -s "$id.png" "$stage/.DirIcon"
mksquashfs "$stage" "$work/files.squashfs" -noappend -all-root -no-xattrs \
  -comp zstd -Xcompression-level 15 -b 1M -processors 2 -no-progress
cat "$runtime" "$work/files.squashfs" > "$name.AppImage"
bash "$tools/appimage_update.sh" "$name.AppImage" "$version"
chmod 755 "$name.AppImage"
(
  cd "$work"
  "$name.AppImage" --appimage-extract >/dev/null
  cmp "$app/transcriber" squashfs-root/usr/lib/transcriber/transcriber
  cmp "$ei" squashfs-root/usr/lib/transcriber/lib/libei.so.1
  cmp "$license" squashfs-root/usr/share/doc/libei/COPYING
  test -x squashfs-root/AppRun
  desktop-file-validate "squashfs-root/$id.desktop"
)
