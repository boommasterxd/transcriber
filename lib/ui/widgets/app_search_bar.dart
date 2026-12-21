import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_dictation_focus.dart';
import '../../core/platform.dart';
import '../../state/settings_controller.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import 'buttons.dart';
import 'motion_transition.dart';
import 'pill_input.dart';

/// Rounded search field for transcripts and dictionary entries.
class AppSearchBar extends ConsumerWidget {
  const AppSearchBar({
    super.key,
    required this.hint,
    required this.search,
    required this.onToggle,
    this.collapsedTitle,
    this.inputFormatters,
  });

  final List<TextInputFormatter>? inputFormatters;
  final Widget? collapsedTitle;
  final VoidCallback onToggle;
  final String hint;
  final ({String query, ValueChanged<String> onChanged}) search;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(
    spacing: AppTheme.toolbarGap,
    children: [
      Expanded(
        child: MotionSize(
          child: MotionPane(
            value: collapsedTitle == null,
            child:
                collapsedTitle ??
                _SearchInput(
                  inputFormatters: inputFormatters,
                  hint: hint,
                  query: search.query,
                  onChanged: search.onChanged,
                ),
          ),
        ),
      ),
      IconCircleButton(
        icon: collapsedTitle == null ? AppIcons.x : AppIcons.search,
        semanticLabel: collapsedTitle == null
            ? ref.watch(stringsProvider).closeSearch
            : hint,
        onTap: onToggle,
      ),
    ],
  );
}

class _SearchInput extends StatefulWidget {
  final List<TextInputFormatter>? inputFormatters;
  const _SearchInput({
    required this.inputFormatters,
    required this.hint,
    required this.query,
    required this.onChanged,
  });

  final String hint;
  final String query;
  final ValueChanged<String> onChanged;

  @override
  State<_SearchInput> createState() => _SearchInputState();
}

class _SearchInputState extends State<_SearchInput> {
  late final _controller = TextEditingController(text: widget.query);
  final _focus = AppDictationFocus();
  Timer? _pendingSearch;
  String? _forwardedQuery;

  @override
  void didUpdateWidget(_SearchInput oldWidget) {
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
    if (widget.query.isEmpty) _returnToSearch();
  }

  void _returnToSearch() {
    _focus.requestFocus();
    // On short screens the empty-state action can be a full viewport below
    // the still-focused input. Wait for the results to lay out first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.query.isNotEmpty) return;
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        duration: AppTheme.motion(context, AppMotion.pageExit),
        curve: AppMotion.travel,
      );
    });
  }

  @override
  void dispose() {
    _pendingSearch?.cancel();
    _focus.dispose();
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
    final narrow = isDesktop && MediaQuery.widthOf(context) < 480;
    return ValueListenableBuilder(
      valueListenable: _controller,
      builder: (context, value, _) => TextField(
        controller: _controller,
        inputFormatters: widget.inputFormatters,
        focusNode: _focus,
        autofocus: true,
        enableIMEPersonalizedLearning: false,
        onChanged: _scheduleSearch,
        onSubmitted: _submitSearch,
        textInputAction: TextInputAction.search,
        textAlignVertical: AppFields.alignment,
        style: AppFields.text(context),
        decoration: pillInput(
          context,
          hint: widget.hint,
          leading: narrow ? null : fieldIcon(AppIcons.search),
          trailing: MotionReveal(
            axis: Axis.horizontal,
            alignment: AlignmentDirectional.centerEnd,
            child: value.text.isEmpty
                ? null
                : fieldAction(
                    tooltip: MaterialLocalizations.of(context)
                        .clearButtonTooltip,
                    onPressed: () {
                      _controller.clear();
                      _submitSearch('');
                    },
                    icon: AppIcons.circleX,
                  ),
          ),
        ),
      ),
    );
  }
}
