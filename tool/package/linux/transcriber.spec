%global debug_package %{nil}
%global _build_id_links none
# All Flutter plugins live under one private RPATH, outside the system ABI.
%global __provides_exclude_from ^/usr/lib/transcriber/.*$
%global __requires_exclude ^lib(audio_decoder_plugin|audioplayers_linux_plugin|file_selector_linux_plugin|flutter_linux_gtk|flutter_secure_storage_linux_plugin|record_linux_plugin|url_launcher_linux_plugin)\\.so.*
Name: transcriber
Version: %{app_version}
Release: 1
Summary: Record, transcribe and summarize voice notes
License: MIT
URL: https://github.com/boommasterxd/transcriber
ExclusiveArch: x86_64
Requires: gtk3, libsecret, at-spi2-core, gtk-layer-shell
Requires: libGLESv2.so.2()(64bit), libEGL.so.1()(64bit), libGL.so.1()(64bit)
Requires: gstreamer1-plugins-base, gstreamer1-plugins-good
Requires: xdg-desktop-portal, libei >= 1.2, /usr/bin/pkcon
Recommends: xorg-x11-server-Xwayland
Recommends: gnome-keyring

%description
Transcriber records and imports audio, creates transcript notes and offers
dictation from a global shortcut. Use your own OpenAI or Google Gemini key.

%install
mkdir -p "%{buildroot}"
cp -a "$TRANSCRIBER_STAGE/usr" "%{buildroot}/"

%files
/usr/bin/transcriber
/usr/lib/transcriber
/usr/share/applications/com.transcriber.app.desktop
/usr/share/pixmaps/com.transcriber.app.png
%license /usr/share/doc/transcriber/copyright
