/// The shortcut syntax follows the XDG Shortcuts specification on both hosts.
final class DesktopPreferences {
  const DesktopPreferences({
    this.dictate = '',
    this.show = '',
    this.keepVisible = false,
    this.background = false,
    this.clipboard = true,
  });

  factory DesktopPreferences.fromList(List<String>? values) {
    if (values case [
      final dictate,
      final show,
      final idle,
      final close,
      final paste,
    ]) {
      final first = validShortcut(dictate) ? dictate : '';
      return DesktopPreferences(
        dictate: first,
        show: validShortcut(show) && show != first ? show : '',
        keepVisible: idle == '1',
        background: close == '1',
        clipboard: paste == '1',
      );
    }
    return const DesktopPreferences();
  }

  final String dictate;
  final String show;
  final bool keepVisible;
  final bool background;
  final bool clipboard;

  bool get hasShortcut => dictate.isNotEmpty || show.isNotEmpty;

  static const copilot = 'SHIFT+LOGO+F23';
  static final _shortcut = RegExp(
    r'^(CTRL\+)?(ALT\+)?(SHIFT\+)?(LOGO\+)?'
    r'([a-z0-9]|F(?:[1-9]|1\d|2[0-4])|space|Insert|Return|Pause|Home|End|'
    r'Page_Up|Page_Down|Up|Down|Left|Right|BackSpace|Delete|XF86Assistant)$',
  );

  static bool validShortcut(String value) {
    if (value.length > 40 || !_shortcut.hasMatch(value)) return false;
    return value.contains('CTRL+') ||
        value.contains('ALT+') ||
        value.contains('LOGO+') ||
        value.split('+').last.startsWith('F') ||
        value == 'XF86Assistant';
  }

  DesktopPreferences copyWith({
    String? dictate,
    String? show,
    bool? keepVisible,
    bool? background,
    bool? clipboard,
  }) => DesktopPreferences(
    dictate: dictate ?? this.dictate,
    show: show ?? this.show,
    keepVisible: keepVisible ?? this.keepVisible,
    background: background ?? this.background,
    clipboard: clipboard ?? this.clipboard,
  );

  List<String> toList() => [
    dictate,
    show,
    keepVisible ? '1' : '0',
    background ? '1' : '0',
    clipboard ? '1' : '0',
  ];
}
