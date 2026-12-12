import 'package:material_ui/material_ui.dart';

import 'app_accent.dart';
import 'color_utils.dart';

/// Neutral surfaces keep the selected accent independent of the canvas.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette._(this.brightness, this.accent);

  final Brightness brightness;
  final Color accent;
  bool get isDark => brightness == Brightness.dark;

  Color get bg => isDark ? Colors.black : Colors.white;
  Color get surface =>
      isDark ? const Color(0xFF171719) : const Color(0xFFF5F5F7);
  Color get elevated => isDark ? const Color(0xFF38383C) : Colors.white;
  Color get ink => isDark ? const Color(0xFFF9F9FA) : const Color(0xFF121214);
  Color get body => isDark ? const Color(0xFFDEDEE2) : const Color(0xFF323236);
  Color get muted => isDark ? const Color(0xFFB4B4BB) : const Color(0xFF5F6069);
  Color get faint => isDark ? const Color(0xFFA8A8B0) : const Color(0xFF64646E);
  Color get line => isDark ? const Color(0xFF2C2C30) : const Color(0xFFE5E5EA);
  Color get line2 => isDark ? const Color(0xFF404046) : const Color(0xFFD4D4DA);
  Color get chip => isDark ? const Color(0xFF27272B) : const Color(0xFFEAEAEF);

  List<Color> get focusIndicatorColors => [bg, action];

  BorderSide fieldFocus(BuildContext context) =>
      MediaQuery.highContrastOf(context)
      ? BorderSide(color: action, width: 2)
      : BorderSide(color: action.withValues(alpha: isDark ? 0.40 : 0.30));

  /// Adjust the swatch only where text needs a contrasting background.
  Color get action =>
      isDark ? mixSrgb(accent, Colors.white, 0.79) : _darkenForWhite(accent);
  Color get onAction => isDark ? Colors.black : Colors.white;
  Color get accentDeep => mixSrgb(action, ink, isDark ? 0.82 : 0.85);
  Color get accentSoft => mixSrgb(accent, bg, isDark ? 0.25 : 0.12);

  static Color _darkenForWhite(Color color) {
    // All five persisted swatches stay recognizable on the light canvas.
    final luminance = color.computeLuminance();
    if (luminance <= 0.18) return color;
    return mixSrgb(color, Colors.black, luminance < 0.23 ? 0.88 : 0.72);
  }

  Color get coral => const Color(0xFFFF5349);
  Color get coralInk =>
      isDark ? const Color(0xFFFF918A) : const Color(0xFFB82924);
  Color get coralSoft =>
      isDark ? const Color(0xFF371A1A) : const Color(0xFFFFEFED);
  Color get mint => const Color(0xFF2AC281);
  Color get mintInk =>
      isDark ? const Color(0xFF70E3B0) : const Color(0xFF086648);
  Color get mintSoft =>
      isDark ? const Color(0xFF113127) : const Color(0xFFE5F7EF);
  // Keep the unplayed track achromatic for every accent and playback state.
  Color get waveOff =>
      isDark ? const Color(0xFF525252) : const Color(0xFFC0C0C0);
  Color get shadow =>
      isDark ? const Color(0x80000000) : const Color(0x10111217);
  Color get shadowLg =>
      isDark ? const Color(0x99000000) : const Color(0x22111217);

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
    if (brightness != other.brightness) return t < 0.5 ? this : other;
    return AppPalette._(brightness, Color.lerp(accent, other.accent, t)!);
  }
}

extension AppPaletteX on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}
