import 'package:material_ui/material_ui.dart';

import 'app_accent.dart';
import 'color_utils.dart';

/// Neutral surfaces keep the selected accent independent of the canvas.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette._(
    this.brightness,
    this.accent, {
    double? shade,
    this._action,
  }) : _shade = shade ?? (brightness == Brightness.dark ? 1 : 0);

  final double _shade;
  final Color? _action;

  Color _tone(Color light, Color dark) {
    if (_shade == 0) return light;
    if (_shade == 1) return dark;
    return Color.lerp(light, dark, _shade)!;
  }

  final Brightness brightness;
  final Color accent;
  bool get isDark => brightness == Brightness.dark;

  Color get bg => _tone(Colors.white, Colors.black);
  Color get surface => _tone(const Color(0xFFF5F5F7), const Color(0xFF171719));
  Color get elevated => _tone(Colors.white, const Color(0xFF38383C));
  Color get ink => _tone(const Color(0xFF121214), const Color(0xFFF9F9FA));
  Color get body => _tone(const Color(0xFF323236), const Color(0xFFDEDEE2));
  Color get muted => _tone(const Color(0xFF5F6069), const Color(0xFFB4B4BB));
  Color get faint => _tone(const Color(0xFF64646E), const Color(0xFFA8A8B0));
  Color get line => _tone(const Color(0xFFE5E5EA), const Color(0xFF2C2C30));
  Color get line2 => _tone(const Color(0xFFD4D4DA), const Color(0xFF404046));
  Color get chip => _tone(const Color(0xFFEAEAEF), const Color(0xFF27272B));

  List<Color> get focusIndicatorColors => [bg, action];

  BorderSide fieldFocus(BuildContext context) =>
      MediaQuery.highContrastOf(context)
      ? BorderSide(color: action, width: 2)
      : BorderSide(color: action.withValues(alpha: isDark ? 0.40 : 0.30));

  /// Adjust the swatch only where text needs a contrasting background.
  Color get action =>
      _action ??
      (isDark ? mixSrgb(accent, Colors.white, 0.79) : _darkenForWhite(accent));
  Color get onAction => _tone(Colors.white, Colors.black);
  Color get accentDeep => mixSrgb(action, ink, 0.85 - 0.03 * _shade);
  Color get accentSoft => mixSrgb(accent, bg, 0.12 + 0.13 * _shade);

  static Color _darkenForWhite(Color color) {
    // All five persisted swatches stay recognizable on the light canvas.
    final luminance = color.computeLuminance();
    if (luminance <= 0.18) return color;
    return mixSrgb(color, Colors.black, luminance < 0.23 ? 0.88 : 0.72);
  }

  Color get coral => const Color(0xFFFF5349);
  Color get coralInk => _tone(const Color(0xFFB82924), const Color(0xFFFF918A));
  Color get coralSoft =>
      _tone(const Color(0xFFFFEFED), const Color(0xFF371A1A));
  Color get mint => const Color(0xFF2AC281);
  Color get mintInk => _tone(const Color(0xFF086648), const Color(0xFF70E3B0));
  Color get mintSoft => _tone(const Color(0xFFE5F7EF), const Color(0xFF113127));
  // Keep the unplayed track achromatic for every accent and playback state.
  Color get waveOff => _tone(const Color(0xFFC0C0C0), const Color(0xFF525252));
  Color get shadow => _tone(const Color(0x10111217), const Color(0x80000000));
  Color get shadowLg => _tone(const Color(0x22111217), const Color(0x99000000));

  factory AppPalette.light(AppAccent accent) =>
      AppPalette._(Brightness.light, accent.color);

  factory AppPalette.dark(AppAccent accent) =>
      AppPalette._(Brightness.dark, accent.color);

  factory AppPalette.from(Brightness brightness, AppAccent accent) =>
      AppPalette._(brightness, accent.color);

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    if (t <= 0 || identical(this, other)) return this;
    if (t >= 1) return other;
    return AppPalette._(
      t < 0.5 ? brightness : other.brightness,
      Color.lerp(accent, other.accent, t)!,
      shade: _shade + (other._shade - _shade) * t,
      action: Color.lerp(action, other.action, t),
    );
  }
}

extension AppPaletteX on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}
