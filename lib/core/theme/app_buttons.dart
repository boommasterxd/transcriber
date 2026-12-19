part of 'app_theme.dart';

/// Shared geometry and type. Each variant overrides only the properties it
/// needs, leaving the remaining states and interactions to the app theme.
abstract final class AppButtons {
  static ButtonStyle get _base => ButtonStyle(
    foregroundBuilder: HoverIntent.button,
    minimumSize: WidgetStatePropertyAll(AppTheme.controlSize),
    visualDensity: isDesktop ? VisualDensity.standard : null,
    padding: isDesktop
        ? const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          )
        : null,
    iconSize: isDesktop
        ? WidgetStatePropertyAll(AppTheme.toolbarIconSize)
        : null,
  );

  static IconButtonThemeData get _icons => IconButtonThemeData(
    style: IconButton.styleFrom(
      minimumSize: AppTheme.controlSize,
      padding: isDesktop ? const EdgeInsets.all(6) : null,
      iconSize: isDesktop ? AppTheme.toolbarIconSize : null,
      visualDensity: isDesktop ? VisualDensity.standard : null,
    ).copyWith(foregroundBuilder: HoverIntent.button),
  );

  static IconButtonThemeData get pillIcons => IconButtonThemeData(
    style: IconButton.styleFrom(
      fixedSize: AppTheme.controlSize,
      padding: EdgeInsets.zero,
    ).copyWith(foregroundBuilder: HoverIntent.button),
  );

  static TextStyle label(Color color) => TextStyle(
    fontSize: AppTheme.actionFontSize,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.15,
    color: color,
  );

  static const decisionInset = 12.0;
  static const _regularLabel = TextStyle(
    fontFamily: AppTheme.fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );
  static final compactLabel = _regularLabel.copyWith(fontSize: 13);
  static TextStyle get segmentLabel => isDesktop ? compactLabel : _regularLabel;
  static BorderRadius get segmentRadius =>
      BorderRadius.circular(isDesktop ? 9 : 12);

  static TextStyle decisionLabel(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium!.copyWith(
        fontSize: isDesktop ? 14 : 15,
        fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
      );

  static ButtonStyle get inlineLink => TextButton.styleFrom(
    padding: EdgeInsets.symmetric(horizontal: AppTheme.actionInset),
  );

  static ButtonStyle get compactAction => TextButton.styleFrom(
    minimumSize: Size(0, AppTheme.controlExtent),
    padding: const EdgeInsets.symmetric(horizontal: 6),
  );

  static const fieldLabel = TextStyle(fontWeight: FontWeight.w700);
  static ButtonStyle get fieldAction => FilledButton.styleFrom(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    padding: EdgeInsets.symmetric(horizontal: 18, vertical: isDesktop ? 7 : 12),
  );

  static ButtonStyle get keyboardDismiss =>
      OutlinedButton.styleFrom(minimumSize: Size(152, AppTheme.actionHeight));

  static ButtonStyle get squareAction =>
      IconButton.styleFrom(minimumSize: Size.square(AppTheme.actionHeight));

  // The enclosing hover group already supplies the moving background.
  static final groupedIcon = IconButton.styleFrom(
    hoverColor: Colors.transparent,
  );
}

/// Semantic variants used in addition to the Material component defaults.
extension AppButtonStyles on AppPalette {
  BoxDecoration get segmentTrack => BoxDecoration(
    border: controlBorder,
    borderRadius: BorderRadius.circular(isDesktop ? 12 : 16),
  );

  BoxDecoration get selectedSegment =>
      BoxDecoration(color: accentSoft, borderRadius: AppButtons.segmentRadius);

  BoxDecoration get softPill => BoxDecoration(
    color: accentSoft,
    borderRadius: BorderRadius.circular(AppTheme.radiusPill),
  );

  BoxDecoration taskMarker(bool done) => BoxDecoration(
    color: controlFill.withValues(alpha: done ? 1 : 0),
    shape: BoxShape.circle,
    border: done ? selectedBorder : controlBorder,
  );

  BoxDecoration optionBadge(bool selected) => BoxDecoration(
    color: selected ? accentSoft : Colors.transparent,
    border: controlBorder,
    borderRadius: AppTheme.preferenceRadius,
  );

  // The accent ring indicates how close the gesture is to pausing.
  ({BoxDecoration surface, Color ink}) pauseTarget(double t) {
    final fill = Color.lerp(accentSoft, controlFill, t)!;
    return (
      surface: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        border: Border.all(
          color: controlFill.withValues(alpha: .25 + .75 * t),
          width: controlOutline.width + (3 - controlOutline.width) * t,
        ),
      ),
      // Interpolating opposite foregrounds would hide the bars midway.
      ink: slideInk(fill),
    );
  }

  ButtonStyle decisionAction(
    TextStyle label, {
    required bool primary,
    required bool destructive,
  }) {
    final bg = destructive ? coralInk : controlFill;
    final fg = destructive ? onCoralInk : onControlFill;
    return TextButton.styleFrom(
      minimumSize: AppTheme.controlSize,
      foregroundColor: primary ? fg : ink,
      backgroundColor: primary ? bg : chip,
      disabledForegroundColor: muted,
      disabledBackgroundColor: chip,
      shape: const StadiumBorder(),
      padding: EdgeInsets.symmetric(
        horizontal: AppButtons.decisionInset,
        vertical: isDesktop ? 7 : 12,
      ),
      textStyle: label,
    );
  }

  ButtonStyle get playbackAction =>
      IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.padded)
          .copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.focused)
                  ? keyboardFocus.copyWith(color: onAction)
                  : null,
            ),
          );

  ButtonStyle get tintedAction => FilledButton.styleFrom(
    foregroundColor: accentDeep,
    backgroundColor: accentSoft,
  );

  ButtonStyle get undoAction => IconButton.styleFrom(
    foregroundColor: accentDeep,
    backgroundColor: accentSoft,
    minimumSize: const Size.square(kMinInteractiveDimension),
  );

  ButtonStyle get resumeAction => TextButton.styleFrom(
    minimumSize: Size(AppTheme.controlExtent, AppTheme.actionHeight),
    padding: EdgeInsets.symmetric(horizontal: AppTheme.actionInset),
    backgroundColor: accentSoft,
    foregroundColor: accentDeep,
  );

  ButtonStyle get mutedAction => TextButton.styleFrom(foregroundColor: muted);

  ButtonStyle cancelAction({required bool destructive}) =>
      TextButton.styleFrom(foregroundColor: destructive ? coralInk : ink);

  ButtonStyle linkedStatus({required double start, required bool warning}) =>
      TextButton.styleFrom(
        foregroundColor: warning ? coralInk : muted,
        padding: EdgeInsetsDirectional.only(
          start: start,
          end: AppTheme.actionInset,
        ),
        alignment: AlignmentDirectional.centerStart,
      );

  ButtonStyle get removeTerm {
    final size = Size.square(AppTheme.fieldActionExtent);
    return IconButton.styleFrom(
      minimumSize: size,
      fixedSize: size,
      padding: EdgeInsets.zero,
    ).copyWith(
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered) ? coralInk : muted,
      ),
    );
  }
}
