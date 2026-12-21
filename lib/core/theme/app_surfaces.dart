part of 'app_theme.dart';

/// Shared surface styles for Material routes and custom Flutter controls.
extension AppSurfaces on AppPalette {
  ScrollbarThemeData get _scrollbar => ScrollbarThemeData(
    radius: const Radius.circular(AppTheme.radiusPill),
    thickness: const WidgetStatePropertyAll(8),
    // Keep the thumb clear of rounded corners without shrinking the viewport.
    mainAxisMargin: 12,
    crossAxisMargin: 2,
    thumbColor: WidgetStateProperty<Color>.fromMap({
      WidgetState.dragged: ink,
      WidgetState.hovered: body,
      WidgetState.any: highContrast ? body : faint.withValues(alpha: .8),
    }),
  );

  TooltipThemeData get _tooltip => TooltipThemeData(
    waitDuration: isDesktop ? const Duration(milliseconds: 600) : null,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    margin: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(
      color: ink,
      borderRadius: BorderRadius.circular(18),
    ),
    textStyle: TextStyle(
      fontFamily: AppTheme.fontFamily,
      color: bg,
      fontSize: 13,
      fontWeight: FontWeight.w500,
    ),
  );

  BoxDecoration get sheetHandle => BoxDecoration(
    color: highContrast ? muted : ink.withValues(alpha: .28),
    borderRadius: BorderRadius.circular(AppTheme.radiusPill),
  );

  BoxDecoration get swipeDeleteSurface =>
      BoxDecoration(color: coral, borderRadius: BorderRadius.circular(18));

  BoxDecoration cardSurface({bool highlighted = false, double? radius}) {
    final tint = highlighted && !highContrast;
    return BoxDecoration(
      color: tint ? null : card,
      border: cardBorder,
      borderRadius: BorderRadius.circular(radius ?? AppTheme.radiusCard),
      // The short vertical ramp avoids banding on wide software renderers.
      gradient: tint
          ? LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [accentSoft, card],
            )
          : null,
    );
  }

  // A virtualized list keeps its absolute row indices. Only the ends of
  // a group paint rounded corners and a horizontal border.
  BoxDecoration cardSlice({required bool first, required bool last}) {
    final corner = Radius.circular(AppTheme.radiusCard);
    final top = first ? corner : Radius.zero;
    final bottom = last ? corner : Radius.zero;
    return cardSurface().copyWith(
      borderRadius: BorderRadius.vertical(top: top, bottom: bottom),
      border: Border(
        left: cardBorder.left,
        right: cardBorder.right,
        top: first ? cardBorder.top : BorderSide.none,
        bottom: last ? cardBorder.bottom : BorderSide.none,
      ),
    );
  }

  Color get cardSelection => accent.withValues(alpha: isDark ? .25 : .12);

  RoundedRectangleBorder get termShape => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppTheme.radiusCard),
    side: cardBorder.top,
  );

  RoundedRectangleBorder _modalShape({bool docked = false}) {
    final radius = Radius.circular(AppTheme.radiusSheet);
    return RoundedRectangleBorder(
      side: controlOutline,
      borderRadius: docked
          ? BorderRadius.vertical(top: radius)
          : BorderRadius.all(radius),
    );
  }

  DialogThemeData get _dialog => DialogThemeData(
    insetPadding: AppTheme.dialogInsets(),
    backgroundColor: bg,
    barrierColor: AppPalette.modalBarrier,
    surfaceTintColor: Colors.transparent,
    shape: _modalShape(),
    clipBehavior: Clip.antiAlias,
  );

  BottomSheetThemeData get _bottomSheet => BottomSheetThemeData(
    modalBackgroundColor: bg,
    modalBarrierColor: AppPalette.modalBarrier,
    surfaceTintColor: Colors.transparent,
    shape: _modalShape(docked: true),
    clipBehavior: Clip.antiAlias,
  );

  PopupMenuThemeData get _menu => PopupMenuThemeData(
    color: surface,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppTheme.radiusCard),
      side: controlOutline,
    ),
  );

  SnackBarThemeData get _snackBar => SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: isDark ? chip : bg,
    contentTextStyle: TextStyle(
      fontFamily: AppTheme.fontFamily,
      color: ink,
      height: 1.32,
      fontSize: isDesktop ? 14 : 15,
      fontWeight: FontWeight.w500,
    ),
    actionTextColor: accentDeep,
    actionBackgroundColor: accentSoft,
    elevation: 0,
    insetPadding: const EdgeInsets.all(16),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(21),
      side: controlOutline,
    ),
  );

  BoxDecoration buttonSurface({required bool filled}) => BoxDecoration(
    color: filled ? buttonFill : chip,
    border: filled && buttonFill != controlFill
        ? Border.fromBorderSide(controlOutline.copyWith(color: action))
        : null,
    borderRadius: BorderRadius.circular(AppTheme.radiusPill),
  );

  BoxDecoration glassSurface({required double radius, required bool floating}) {
    // Precompose the dock tint so scrolling never samples the content below.
    Color frost(Color color, double alpha) => floating && !highContrast
        ? Color.alphaBlend(color.withValues(alpha: alpha), bg)
        : color;
    return BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [frost(glassTint, .88), frost(surface, .72)],
      ),
      border: controlBorder,
      boxShadow: [
        BoxShadow(
          color: floating ? shadowLg : shadow,
          blurRadius: floating ? 26 : 10,
          offset: Offset(0, floating ? 7 : 2),
        ),
      ],
    );
  }

  BoxDecoration get pillSurface => BoxDecoration(
    borderRadius: BorderRadius.circular(32),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.alphaBlend(
          accent.withValues(alpha: isDark ? .16 : .09),
          pillBase,
        ),
        pillBase,
        Color.alphaBlend(accent.withValues(alpha: .035), pillBase),
      ],
    ),
    border: controlBorder,
    boxShadow: const [
      BoxShadow(color: Color(0x1F000000), blurRadius: 10, offset: Offset(0, 3)),
      BoxShadow(color: Color(0x14000000), blurRadius: 3, offset: Offset(0, 1)),
    ],
  );
}
