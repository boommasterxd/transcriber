import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/toast.dart';
import '../../../../state/note_detail_provider.dart';
import '../../../widgets/hover_menu.dart';
import '../../../widgets/note_actions.dart';
import '../../../widgets/note_export.dart';

enum _Action { open, copy, share, save, delete }

class NoteContextMenu extends ConsumerStatefulWidget {
  const NoteContextMenu({
    super.key,
    required this.id,
    required this.strings,
    required this.onOpen,
    required this.builder,
  });

  final String id;
  final AppStrings strings;
  final VoidCallback onOpen;
  final Widget Function(bool menuOpen) builder;

  @override
  ConsumerState<NoteContextMenu> createState() => _NoteContextMenuState();
}

class _NoteContextMenuState extends ConsumerState<NoteContextMenu> {
  bool _menuOpen = false;
  AppStrings get strings => widget.strings;

  @override
  Widget build(BuildContext context) {
    void rowMenu() => unawaited(_show(null));
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.contextMenu): rowMenu,
        const SingleActivator(LogicalKeyboardKey.f10, shift: true): rowMenu,
      },
      child: GestureDetector(
        onSecondaryTapUp: (event) => _show(event.globalPosition),
        onLongPress: rowMenu,
        child: widget.builder(_menuOpen),
      ),
    );
  }

  RelativeRect _position(BuildContext context, Offset? point) {
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    if (point != null) {
      return RelativeRect.fromSize(
        overlay.globalToLocal(point) & Size.zero,
        overlay.size,
      );
    }
    final row = context.findRenderObject()! as RenderBox;
    final top = row.localToGlobal(Offset.zero, ancestor: overlay);
    final bottom = top.dy + row.size.height;
    final safe = MediaQuery.paddingOf(context);
    final height =
        (isDesktop ? 38 : kMinInteractiveDimension) * _Action.values.length +
        25;
    final above = top.dy - height - 4;
    final fitsBelow = bottom + height + 12 <= overlay.size.height - safe.bottom;
    final y = fitsBelow || above < safe.top + 8 ? bottom + 4 : above;
    return RelativeRect.fromSize(
      Offset(top.dx + 12, y) & Size.zero,
      overlay.size,
    );
  }

  Future<void> _show(Offset? point) async {
    if (_menuOpen) return;
    setState(() => _menuOpen = true);
    final _Action? action;
    try {
      action = await _chooseAction(point);
    } finally {
      if (mounted) setState(() => _menuOpen = false);
    }
    if (!mounted || action == null) return;
    switch (action) {
      case _Action.open:
        widget.onOpen();
      case _Action.delete:
        await confirmAndDeleteNote(context, ref, widget.id, strings);
      case _Action.copy || _Action.share || _Action.save:
        await _export(action);
    }
  }

  Future<_Action?> _chooseAction(Offset? point) {
    Tooltip.dismissAllToolTips();
    return showMenu<_Action>(
      context: context,
      popUpAnimationStyle: AppTheme.overlayMotion(context),
      position: _position(context, point),
      constraints: BoxConstraints(
        minWidth: isDesktop ? 164 : 184,
        maxWidth: 280,
      ),
      clipBehavior: Clip.antiAlias,
      requestFocus: true,
      items: [
        HoverMenu<_Action>(
          items: [
            _item(context, _Action.open, AppIcons.fileText, strings.menuOpen),
            _item(context, _Action.copy, AppIcons.copy, strings.menuCopy),
            _item(context, _Action.share, AppIcons.share, strings.menuShare),
            _item(
              context,
              _Action.save,
              AppIcons.download,
              strings.desktopSave,
            ),
            const PopupMenuDivider(height: 9),
            _item(context, _Action.delete, AppIcons.trash2, strings.menuDelete),
          ],
        ),
      ],
    );
  }

  PopupMenuItem<_Action> _item(
    BuildContext context,
    _Action action,
    IconData icon,
    String label,
  ) {
    final palette = context.palette;
    final color = action == _Action.delete ? palette.coralInk : palette.ink;
    return menuAction(action, icon, label, color);
  }

  Future<void> _export(_Action action) async {
    // Keep an off-page detail alive only for this explicit request.
    final detail = ref.listenManual(
      noteDetailProvider(widget.id).future,
      (_, _) {},
    );
    try {
      final note = await detail.read();
      if (!mounted) return;
      if (note == null) {
        showAppToast(strings.noteLoadFailed, isError: true);
      } else if (action == _Action.save) {
        await exportTranscriptNote(context, note, strings);
      } else if (action == _Action.share) {
        await shareTranscriptNote(context, note, strings);
      } else if (await copyTranscriptText(
            context,
            note.fullTranscriptText,
            strings,
          ) &&
          mounted) {
        showAppToast(strings.shCopied);
      }
    } on Exception {
      if (mounted) showAppToast(strings.noteLoadFailed, isError: true);
    } finally {
      detail.close();
    }
  }
}
