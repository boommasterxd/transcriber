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
import '../../../widgets/note_actions.dart';
import '../../../widgets/note_export.dart';

enum _Action { open, copy, share, save, delete }

class NoteContextMenu extends ConsumerWidget {
  const NoteContextMenu({
    super.key,
    required this.id,
    required this.strings,
    required this.onOpen,
    required this.child,
  });

  final String id;
  final AppStrings strings;
  final VoidCallback onOpen;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void rowMenu() => unawaited(_show(context, ref, null));
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.contextMenu): rowMenu,
        const SingleActivator(LogicalKeyboardKey.f10, shift: true): rowMenu,
      },
      child: GestureDetector(
        onSecondaryTapUp: (event) => _show(context, ref, event.globalPosition),
        onLongPress: rowMenu,
        child: child,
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

  Future<void> _show(BuildContext context, WidgetRef ref, Offset? point) async {
    Tooltip.dismissAllToolTips();
    final palette = context.palette;
    final action = await showMenu<_Action>(
      context: context,
      position: _position(context, point),
      constraints: BoxConstraints(
        minWidth: isDesktop ? 164 : 184,
        maxWidth: 280,
      ),
      color: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        side: BorderSide(color: palette.line),
      ),
      clipBehavior: Clip.antiAlias,
      requestFocus: true,
      items: [
        _item(context, _Action.open, AppIcons.fileText, strings.menuOpen),
        _item(context, _Action.copy, AppIcons.copy, strings.menuCopy),
        _item(context, _Action.share, AppIcons.share, strings.menuShare),
        _item(context, _Action.save, AppIcons.download, strings.desktopSave),
        PopupMenuDivider(height: 9, color: palette.line),
        _item(context, _Action.delete, AppIcons.trash2, strings.menuDelete),
      ],
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case _Action.open:
        onOpen();
      case _Action.delete:
        await confirmAndDeleteNote(context, ref, id, strings);
      case _Action.copy || _Action.share || _Action.save:
        await _export(context, ref, action);
    }
  }

  PopupMenuItem<_Action> _item(
    BuildContext context,
    _Action action,
    IconData icon,
    String label,
  ) {
    final palette = context.palette;
    final color = action == _Action.delete ? palette.coralInk : palette.ink;
    return PopupMenuItem(
      value: action,
      height: isDesktop ? 38 : kMinInteractiveDimension,
      child: Row(
        children: [
          Icon(icon, size: isDesktop ? 18 : 21, color: color),
          const SizedBox(width: 12),
          Flexible(
            child: Text(label, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
  }

  Future<void> _export(
    BuildContext context,
    WidgetRef ref,
    _Action action,
  ) async {
    // Keep an off-page detail alive only for this explicit request.
    final detail = ref.listenManual(noteDetailProvider(id).future, (_, _) {});
    try {
      final note = await detail.read();
      if (!context.mounted) return;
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
          context.mounted) {
        showAppToast(strings.shCopied);
      }
    } on Exception {
      if (context.mounted) showAppToast(strings.noteLoadFailed, isError: true);
    } finally {
      detail.close();
    }
  }
}
