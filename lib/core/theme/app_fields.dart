part of 'app_theme.dart';

/// One state model for every input, including setup before a profile exists.
abstract final class AppFields {
  static const alignment = TextAlignVertical.center;

  static InputDecorationThemeData _theme(
    AppPalette palette,
    TextTheme type, {
    bool credential = false,
  }) {
    final border = OutlineInputBorder(
      borderRadius: credential
          ? AppTheme.preferenceRadius
          : BorderRadius.circular(AppTheme.radiusPill),
      borderSide: palette.controlOutline,
    );
    final error = border.copyWith(borderSide: palette.fieldError);
    final height = credential
        ? AppTheme.fieldActionExtent
        : AppTheme.controlExtent;
    return InputDecorationThemeData(
      // A generic border alone lets Material substitute its own stroke.
      border: border,
      enabledBorder: border,
      disabledBorder: border,
      focusedBorder: border.copyWith(borderSide: palette.fieldFocus),
      errorBorder: error,
      focusedErrorBorder: error,
      filled: true,
      fillColor: palette.surface,
      hoverColor: palette.action.withValues(alpha: .035),
      prefixIconColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.focused)
            ? palette.action
            : palette.muted,
      ),
      isDense: isDesktop,
      hintMaxLines: 1,
      hintStyle: credential
          ? type.bodyMedium?.copyWith(color: palette.muted)
          : type.bodyLarge?.copyWith(
              color: palette.muted,
              fontSize: AppTheme.actionFontSize,
            ),
      constraints: BoxConstraints(minHeight: height),
      prefixIconConstraints: isDesktop
          ? BoxConstraints.tightFor(width: height, height: height)
          : null,
      suffixIconConstraints: isDesktop
          ? const BoxConstraints(minHeight: AppTheme.desktopControl)
          : null,
      contentPadding: _padding(credential),
    );
  }

  static EdgeInsets _padding(bool credential) {
    if (credential) return EdgeInsets.symmetric(vertical: isDesktop ? 7 : 12);
    return EdgeInsets.symmetric(
      vertical: isDesktop ? 4 : 12,
      horizontal: isDesktop ? 12 : 18,
    );
  }

  static TextStyle text(BuildContext context, {bool credential = false}) {
    final palette = context.palette;
    return WidgetStateTextStyle.resolveWith((states) {
      final color = states.contains(WidgetState.disabled)
          ? palette.disabledInk
          : palette.ink;
      return credential
          ? AppTheme.mono(color: color, size: 14)
          : TextStyle(color: color, fontSize: AppTheme.actionFontSize);
    });
  }

  static InputDecoration credential(
    BuildContext context, {
    required String hint,
    required Widget leading,
    required Widget trailing,
  }) =>
      InputDecoration(
        hintText: hint,
        prefixIcon: leading,
        suffixIcon: trailing,
      ).applyDefaults(
        _theme(context.palette, Theme.of(context).textTheme, credential: true),
      );

  // The scrolling editor is inside an InputDecorator which owns the outline.
  static InputDecoration embedded(Widget hint) => InputDecoration(
    isCollapsed: true,
    // The outer decorator has already applied the platform density. Applying
    // compact density again shifts both the text and caret down on desktop.
    visualDensity: VisualDensity.standard,
    filled: false,
    constraints: const BoxConstraints(),
    contentPadding: EdgeInsets.zero,
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    disabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
    errorBorder: InputBorder.none,
    focusedErrorBorder: InputBorder.none,
    maintainHintSize: false,
    hint: hint,
  );
}
