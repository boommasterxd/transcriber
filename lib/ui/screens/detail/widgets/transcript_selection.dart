import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import 'note_detail_interactions.dart';

/// One selection across the lazy paragraphs. Both the toolbar and keyboard
/// use the same protected Android clipboard as the full transcript action.
class TranscriptSelection extends StatefulWidget {
  const TranscriptSelection({
    super.key,
    required this.strings,
    required this.fullText,
    required this.onInteraction,
    required this.child,
  });

  final AppStrings strings;
  final String Function() fullText;
  final VoidCallback onInteraction;
  final Widget child;

  @override
  State<TranscriptSelection> createState() => _TranscriptSelectionState();
}

class _TranscriptSelectionState extends State<TranscriptSelection> {
  final _area = GlobalKey<SelectionAreaState>();
  String? _selected;
  bool _all = false;

  void _selectAll(SelectionChangedCause cause) {
    // Flutter only knows the visible paragraphs of a lazy list. Read the
    // entire transcript on Copy, and only for an explicit Select All.
    _area.currentState?.selectableRegion.selectAll(cause);
    _all = _selected?.isNotEmpty ?? false;
  }

  void _copy() {
    final text = _selected;
    if (text != null && text.isNotEmpty) {
      copyTranscriptText(_all ? widget.fullText() : text, widget.strings);
    }
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: (event) {
          if (event.depth == 0 &&
              (event is ScrollUpdateNotification ||
                  event is ScrollStartNotification &&
                      event.dragDetails != null)) {
            widget.onInteraction();
          }
          return false;
        },
        child: Actions(
          actions: {
            SelectAllTextIntent: CallbackAction<SelectAllTextIntent>(
              onInvoke: (_) {
                _selectAll(SelectionChangedCause.keyboard);
                return null;
              },
            ),
            CopySelectionTextIntent: CallbackAction<CopySelectionTextIntent>(
              onInvoke: (_) {
                _copy();
                return null;
              },
            ),
          },
          child: SelectionArea(
            key: _area,
            onSelectionChanged: (content) {
              _all = false;
              _selected = content?.plainText;
              if (_selected?.isNotEmpty ?? false) widget.onInteraction();
            },
            contextMenuBuilder: _menu,
            child: widget.child,
          ),
        ),
      );

  Widget _menu(BuildContext context, SelectableRegionState region) =>
      AdaptiveTextSelectionToolbar.buttonItems(
        anchors: region.contextMenuAnchors,
        buttonItems: [
          ContextMenuButtonItem(
            type: ContextMenuButtonType.copy,
            onPressed: () {
              _copy();
              region.hideToolbar();
              region.clearSelection();
            },
          ),
          ContextMenuButtonItem(
            type: ContextMenuButtonType.selectAll,
            onPressed: () => _selectAll(SelectionChangedCause.toolbar),
          ),
        ],
      );
}
