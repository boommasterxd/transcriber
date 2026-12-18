import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../widgets/motion_transition.dart';

/// Rounded search field for transcripts and dictionary entries.
class HomeSearchBar extends StatefulWidget {
  const HomeSearchBar({
    super.key,
    required this.hint,
    required this.onChanged,
    this.query = '',
    this.autofocus = false,
  });

  final bool autofocus;
  final String hint;
  final ValueChanged<String> onChanged;
  final String query;

  @override
  State<HomeSearchBar> createState() => _HomeSearchBarState();
}

class _HomeSearchBarState extends State<HomeSearchBar> {
  late final _controller = TextEditingController(text: widget.query);
  Timer? _pendingSearch;
  String? _forwardedQuery;

  @override
  void didUpdateWidget(HomeSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query == widget.query) return;
    if (widget.query == _forwardedQuery) {
      _forwardedQuery = null;
      return;
    }
    if (_controller.text != widget.query) {
      _pendingSearch?.cancel();
      _controller.value = TextEditingValue(
        text: widget.query,
        selection: TextSelection.collapsed(offset: widget.query.length),
      );
    }
  }

  @override
  void dispose() {
    _pendingSearch?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _scheduleSearch(String query) {
    _pendingSearch?.cancel();
    _pendingSearch = Timer(
      const Duration(milliseconds: 180),
      () => _submitSearch(query),
    );
  }

  void _submitSearch(String query) {
    _pendingSearch?.cancel();
    _forwardedQuery = query;
    widget.onChanged(query);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final narrow = isDesktop && MediaQuery.widthOf(context) < 480;
    const iconBounds = BoxConstraints.tightFor(
      width: AppTheme.desktopControl,
      height: AppTheme.desktopControl,
    );
    return ValueListenableBuilder(
      valueListenable: _controller,
      builder: (context, value, _) => TextField(
        controller: _controller,
        autofocus: widget.autofocus,
        enableIMEPersonalizedLearning: false,
        onChanged: _scheduleSearch,
        onSubmitted: _submitSearch,
        textInputAction: TextInputAction.search,
        textAlignVertical: isDesktop ? TextAlignVertical.center : null,
        style: TextStyle(fontSize: AppTheme.actionFontSize, color: palette.ink),
        cursorColor: palette.action,
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: palette.muted,
            fontSize: AppTheme.actionFontSize,
          ),
          filled: true,
          isDense: isDesktop ? true : null,
          fillColor: palette.surface,
          contentPadding: EdgeInsets.symmetric(
            vertical: isDesktop ? 4 : 12,
            horizontal: isDesktop ? 12 : 18,
          ),
          prefixIcon: narrow
              ? null
              : Icon(AppIcons.search, size: isDesktop ? 18 : 23),
          prefixIconConstraints: isDesktop ? iconBounds : null,
          suffixIconConstraints: isDesktop
              ? const BoxConstraints(minHeight: AppTheme.desktopControl)
              : null,
          suffixIcon: MotionReveal(
            axis: Axis.horizontal,
            alignment: AlignmentDirectional.centerEnd,
            child: value.text.isEmpty
                ? null
                : IconButton(
                    tooltip: MaterialLocalizations.of(context)
                        .clearButtonTooltip,
                    onPressed: () {
                      _controller.clear();
                      _submitSearch('');
                    },
                    icon: Icon(AppIcons.circleX, size: isDesktop ? 16 : 20),
                  ),
          ),
          border: _outline(BorderSide.none),
          focusedBorder: _outline(palette.fieldFocus(context)),
          constraints: BoxConstraints(minHeight: AppTheme.controlExtent),
        ),
      ),
    );
  }

  OutlineInputBorder _outline(BorderSide border) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppTheme.radiusPill),
    borderSide: border,
  );
}
