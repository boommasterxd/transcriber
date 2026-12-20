import 'package:material_ui/material_ui.dart';

import 'app_accent.dart';
import 'app_canvas.dart';
import 'color_utils.dart';

typedef _AccentTones = ({
  Color accent,
  Color action,
  Color buttonFill,
  Color deep,
  Color soft,
  Color waveHighlight,
});

/// Neutral surfaces keep the selected accent independent of the canvas.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  AppPalette._(
    this.brightness,
    this._selection, {
    double? shade,
    required this._highContrast,
    this._controlFill,
    this._tones,
  }) : _shade = shade ?? (brightness == Brightness.dark ? 1 : 0);

  final double _shade;
  final bool _highContrast;
  final Color? _controlFill;
  final _AccentTones? _tones;

  Color _tone(Color light, Color dark) {
    if (_shade == 0) return light;
    if (_shade == 1) return dark;
    return Color.lerp(light, dark, _shade)!;
  }

  final Brightness brightness;
  final AppAccent _selection;
  Color get accent => _tones?.accent ?? _selection.color;
  bool get isDark => brightness == Brightness.dark;
  bool get highContrast => _highContrast;

  Color get bg => _tone(Colors.white, Colors.black);
  late final AppCanvas canvas = AppCanvas(
    bg,
    accent,
    highContrast ? 0 : 0.075 + 0.065 * _shade,
  );
  static const _darkSurface = Color(0xFF171719);
  Color get surface => _tone(const Color(0xFFF5F5F7), _darkSurface);
  Color get card => _tone(Colors.white, _darkSurface);
  Color get elevated => _tone(Colors.white, const Color(0xFF38383C));
  Color get ink => _tone(const Color(0xFF121214), const Color(0xFFF9F9FA));
  Color get body => _tone(const Color(0xFF323236), const Color(0xFFDEDEE2));
  Color get muted => _tone(const Color(0xFF5F6069), const Color(0xFFB4B4BB));
  Color get faint => _tone(const Color(0xFF64646E), const Color(0xFFA8A8B0));
  Color get line => _tone(const Color(0xFFE5E5EA), const Color(0xFF2C2C30));
  Color get line2 => _tone(const Color(0xFFD4D4DA), const Color(0xFF404046));
  Color get chip => _tone(const Color(0xFFEAEAEF), const Color(0xFF27272B));
  late final Color disabledInk = ink.withValues(alpha: .38);
  late final Color secondaryDisabled = muted.withValues(alpha: .62);
  late final Color hoverTint = action.withValues(alpha: .10);
  late final Color switchPress = action.withValues(alpha: .12);
  late final Color switchHover = action.withValues(alpha: .16);
  static const modalBarrier = Color(0x73000000);
  static const expandingBarrier = Color(0x2E000000);

  // Inputs, switches and other outlined controls keep the same edge even
  // when disabled. Only their contents and fill indicate availability.
  late final BorderSide controlOutline = _highContrast
      ? BorderSide(color: body, width: 2)
      : BorderSide(color: line2, width: .75);
  late final Border controlBorder = Border.fromBorderSide(controlOutline);
  // The same subtle edge separates a segmented control from its parent card.
  late final Border cardBorder = _highContrast
      ? controlBorder
      : Border.fromBorderSide(controlOutline.copyWith(color: line));
  late final Border selectedBorder = Border.fromBorderSide(
    controlOutline.copyWith(color: controlFill),
  );
  late final Border illustrationBorder = Border.fromBorderSide(
    controlOutline.copyWith(color: accent.withValues(alpha: .24)),
  );
  late final Border badgeBorder = Border.all(color: surface, width: 2);

  // Focus, errors and separators have different jobs from a resting outline.
  late final BorderSide fieldFocus = _highContrast
      ? BorderSide(color: ink, width: 3)
      : BorderSide(color: Color.lerp(line2, muted, .62)!);
  late final BorderSide fieldError = BorderSide(
    color: coralInk,
    width: _highContrast ? 2 : 1,
  );
  static const focusWidth = 2.0;
  late final BorderSide keyboardFocus = BorderSide(
    color: action,
    width: focusWidth,
  );
  late final Border focusBorder = Border.fromBorderSide(keyboardFocus);
  late final Color glassTint = _tone(Colors.white, const Color(0xFF222225));
  late final Color pillBase = _tone(Colors.white, const Color(0xff19191c));

  ({Color offTrack, Color onTrack, Color offKnob, Color onKnob}) switchColors(
    bool disabled,
  ) => disabled
      ? (
          offTrack: chip.withValues(alpha: .12),
          onTrack: ink.withValues(alpha: .12),
          offKnob: disabledInk,
          onKnob: bg,
        )
      : (
          offTrack: chip,
          onTrack: controlFill,
          offKnob: body,
          onKnob: onControlFill,
        );

  List<Color> get focusIndicatorColors => [bg, action];

  late final Color action =
      _tones?.action ??
      (isDark ? mixSrgb(accent, Colors.white, 0.79) : _darkenForWhite(accent));

  // Solid controls and selection markers use white on blue (A11Y-08).
  // Highlights and focus indicators retain their contrast-based foreground.
  Color get controlFill => _controlFill ?? action;
  late final Color onControlFill = _controlInk(controlFill);

  // Keep the choice stable across rounding differences in interpolated colors.
  Color _controlInk(Color fill) =>
      _selection == AppAccent.blue ? Colors.white : _foreground(fill);

  // The slide-to-pause target starts on a pale tint in light mode.
  Color slideInk(Color fill) => isDark ? _controlInk(fill) : _foreground(fill);

  // Large buttons can keep a deeper fill behind the contrasting action edge.
  Color get buttonFill => _tones?.buttonFill ?? controlFill;

  // Keep the label legible even while animating to a darker accent.
  static Color _foreground(Color fill) =>
      fill.computeLuminance() > 0.179 ? Colors.black : Colors.white;

  late final Color onAction = _foreground(action);
  late final Color onButtonFill = _controlInk(buttonFill);
  Color get accentDeep =>
      _tones?.deep ?? mixSrgb(action, ink, 0.85 - 0.03 * _shade);
  Color get accentSoft =>
      _tones?.soft ?? mixSrgb(accent, bg, 0.12 + 0.13 * _shade);
  Color get waveHighlight =>
      _tones?.waveHighlight ?? mixSrgb(accent, Colors.white, 0.6);

  static Color _darkenForWhite(Color color) {
    final luminance = color.computeLuminance();
    if (luminance <= 0.18) return color;
    return mixSrgb(color, Colors.black, luminance < 0.23 ? 0.88 : 0.72);
  }

  Color get coral => const Color(0xFFFF5349);
  Color get onCoral => _foreground(coral);
  Color get coralInk => _tone(const Color(0xFFB82924), const Color(0xFFFF918A));
  Color get onCoralInk => _foreground(coralInk);
  Color get coralSoft =>
      _tone(const Color(0xFFFFEFED), const Color(0xFF371A1A));
  Color get mint => const Color(0xFF2AC281);
  Color get mintInk => _tone(const Color(0xFF086648), const Color(0xFF70E3B0));
  Color get mintSoft => _tone(const Color(0xFFE5F7EF), const Color(0xFF113127));
  Color get amberInk => _tone(const Color(0xFF896300), const Color(0xFFFFD65A));
  // Keep the unplayed track achromatic for every accent and playback state.
  Color get waveOff => _tone(const Color(0xFFC0C0C0), const Color(0xFF525252));
  Color get shadow => _tone(const Color(0x10111217), const Color(0x80000000));
  Color get shadowLg => _tone(const Color(0x22111217), const Color(0x99000000));

  factory AppPalette.light(AppAccent accent) =>
      AppPalette.from(Brightness.light, accent);

  factory AppPalette.dark(AppAccent accent) =>
      AppPalette.from(Brightness.dark, accent);

  factory AppPalette.from(
    Brightness brightness,
    AppAccent accent, {
    bool highContrast = false,
  }) {
    if (accent != AppAccent.wine) {
      return AppPalette._(
        brightness,
        accent,
        highContrast: highContrast,
        controlFill: highContrast && accent == AppAccent.blue
            ? const Color(0xFF2462C3)
            : null,
      );
    }

    // Keep the fill and waveform saturated instead of tinting wine with white.
    final dark = brightness == Brightness.dark;
    final color = accent.color;
    return AppPalette._(
      brightness,
      accent,
      highContrast: highContrast,
      tones: (
        accent: color,
        action: dark ? const Color(0xFFC51E2B) : color,
        buttonFill: dark ? const Color(0xFF8C1020) : color,
        deep: dark ? const Color(0xFFFFF1E8) : color,
        soft: dark ? const Color(0xFF39070E) : const Color(0xFFF2EBE8),
        waveHighlight: const Color(0xFFC72B25),
      ),
    );
  }

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    if (t <= 0 || identical(this, other)) return this;
    if (t >= 1) return other;
    final nearest = t < 0.5 ? this : other;
    return AppPalette._(
      nearest.brightness,
      nearest._selection,
      highContrast: nearest._highContrast,
      shade: _shade + (other._shade - _shade) * t,
      controlFill: Color.lerp(controlFill, other.controlFill, t),
      tones: (
        accent: Color.lerp(accent, other.accent, t)!,
        action: Color.lerp(action, other.action, t)!,
        buttonFill: Color.lerp(buttonFill, other.buttonFill, t)!,
        deep: Color.lerp(accentDeep, other.accentDeep, t)!,
        soft: Color.lerp(accentSoft, other.accentSoft, t)!,
        waveHighlight: Color.lerp(waveHighlight, other.waveHighlight, t)!,
      ),
    );
  }
}

extension AppPaletteX on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}
