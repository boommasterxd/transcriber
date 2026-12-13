import 'dart:async';

import 'package:material_ui/material_ui.dart';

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
    return ValueListenableBuilder(
      valueListenable: _controller,
      builder: (context, value, _) => TextField(
        controller: _controller,
        autofocus: widget.autofocus,
        enableIMEPersonalizedLearning: false,
        onChanged: _scheduleSearch,
        onSubmitted: _submitSearch,
        textInputAction: TextInputAction.search,
        style: TextStyle(fontSize: 16, color: palette.ink),
        cursorColor: palette.action,
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: palette.muted),
          filled: true,
          fillColor: palette.surface,
          contentPadding: const EdgeInsets.symmetric(
            vertical: 12,
            horizontal: 18,
          ),
          prefixIcon: const Icon(Icons.search_rounded, size: 23),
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
                    icon: const Icon(Icons.cancel_rounded, size: 20),
                  ),
          ),
          border: _outline(BorderSide.none),
          focusedBorder: _outline(palette.fieldFocus(context)),
          constraints: const BoxConstraints(minHeight: 48),
        ),
      ),
    );
  }

  OutlineInputBorder _outline(BorderSide border) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppTheme.radiusPill),
    borderSide: border,
  );
}
