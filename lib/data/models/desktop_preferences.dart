enum DesktopShortcutAction { dictate, show, pause, discard }

enum DesktopPillPosition {
  bottomCenter,
  bottomLeft,
  bottomRight,
  topCenter,
  topLeft,
  topRight,
}

/// The shortcut syntax follows the XDG Shortcuts specification on both hosts.
final class DesktopPreferences {
  const DesktopPreferences({
    this.shortcuts = const {},
    this.pillPosition = DesktopPillPosition.bottomCenter,
    this.keepVisible = false,
    this.background = false,
    this.clipboard = true,
  });

  static const fresh = DesktopPreferences(
    shortcuts: {DesktopShortcutAction.dictate: 'CTRL+SHIFT+d'},
    background: true,
  );

  factory DesktopPreferences.fromList(List<String>? values) {
    if (values == null || values.length < 5) return const DesktopPreferences();
    final bindings = <DesktopShortcutAction, String>{};
    final savedKeys = [
      values[0],
      values[1],
      if (values.length > 5) values[5],
      if (values.length > 6) values[6],
    ];
    for (final (index, key) in savedKeys.indexed) {
      if (validShortcut(key) && !bindings.containsValue(key)) {
        bindings[DesktopShortcutAction.values[index]] = key;
      }
    }
    final position = values.length > 7 ? values[7] : '';
    return DesktopPreferences(
      shortcuts: Map.unmodifiable(bindings),
      pillPosition:
          DesktopPillPosition.values.asNameMap()[position] ??
          DesktopPillPosition.bottomCenter,
      keepVisible: values[2] == '1',
      background: values[3] == '1',
      clipboard: values[4] == '1',
    );
  }

  final Map<DesktopShortcutAction, String> shortcuts;
  final DesktopPillPosition pillPosition;
  final bool keepVisible;
  final bool background;
  final bool clipboard;

  String shortcut(DesktopShortcutAction action) => shortcuts[action] ?? '';
  String get dictate => shortcut(DesktopShortcutAction.dictate);
  String get show => shortcut(DesktopShortcutAction.show);
  bool get hasShortcut => shortcuts.values.any((key) => key.isNotEmpty);

  DesktopPreferences withShortcut(DesktopShortcutAction action, String key) =>
      copyWith(shortcuts: Map.unmodifiable({...shortcuts, action: key}));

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
    Map<DesktopShortcutAction, String>? shortcuts,
    DesktopPillPosition? pillPosition,
    bool? keepVisible,
    bool? background,
    bool? clipboard,
  }) => DesktopPreferences(
    shortcuts: shortcuts ?? this.shortcuts,
    pillPosition: pillPosition ?? this.pillPosition,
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
    shortcut(DesktopShortcutAction.pause),
    shortcut(DesktopShortcutAction.discard),
    pillPosition.name,
  ];
}
