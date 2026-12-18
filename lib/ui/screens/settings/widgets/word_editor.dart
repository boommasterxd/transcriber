import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/state_message.dart';
import '../../../widgets/preference_layout.dart';
import '../../../widgets/motion_transition.dart';

/// The keyboard action and the trailing button submit the same edit.
/// New entries keep focus so a list can be entered without reopening a sheet.
class WordEditor extends ConsumerStatefulWidget {
  const WordEditor({super.key, this.previous, this.onDone});

  final String? previous;
  final VoidCallback? onDone;

  @override
  ConsumerState<WordEditor> createState() => _WordEditorState();
}

class _WordEditorState extends ConsumerState<WordEditor> {
  late final _controller = TextEditingController(text: widget.previous);
  final _focus = FocusNode();
  String? _error;
  bool _busy = false;
  bool get _editing => widget.previous != null;

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  String? _validate(AppStrings s, SpeechPreferences prefs) {
    final text = _controller.text;
    if (text.length > SpeechPreferences.maxInputLength) return s.wordCapacity;
    final terms = prefs.newWords(text, replacing: widget.previous);
    if (terms.isEmpty) return s.wordDuplicate;
    if (!terms.every(SpeechPreferences.valid)) return s.wordInvalid;
    if (!_editing &&
        terms.length + prefs.words.length > SpeechPreferences.maxWords) {
      return s.wordCapacity;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_controller.text.trim().isEmpty) {
      _focus.requestFocus();
      return;
    }
    final s = ref.read(stringsProvider);
    final prefs = ref.read(speechPreferencesProvider).requireValue;
    final error = _validate(s, prefs);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() => _busy = true);
    final saved = await ref
        .read(speechPreferencesProvider.notifier)
        .changeWord(previous: widget.previous, next: _controller.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = saved ? null : s.wordSaveError;
    });
    if (!saved) return;
    if (_editing) {
      widget.onDone?.call();
    } else {
      _controller.clear();
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final p = context.palette;
    final content = Row(
      children: [
        if (_editing)
          IconButton(
            tooltip: s.cancel,
            onPressed: _busy ? null : widget.onDone,
            icon: const Icon(AppIcons.x, size: 20),
          )
        else
          SizedBox(width: isDesktop ? 12 : 19),
        Expanded(
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.enter): _submit,
              const SingleActivator(LogicalKeyboardKey.numpadEnter): _submit,
            },
            child: MotionSize(child: _field(s)),
          ),
        ),
        IconButton(
          tooltip: _editing ? s.shSave : s.wordAdd,
          onPressed: _busy ? null : _submit,
          color: p.accentDeep,
          icon: MotionSwap(
            value: _busy,
            child: _busy
                ? BusyDots(label: s.loading, width: 23)
                : Icon(_editing ? AppIcons.check : AppIcons.plus),
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListenableBuilder(
          listenable: _focus,
          child: content,
          builder: (context, row) => DecoratedBox(
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: PreferenceLayout.radius,
              border: Border.fromBorderSide(
                _focus.hasFocus
                    ? p.fieldFocus(context)
                    : BorderSide(color: p.line),
              ),
            ),
            child: Padding(
              padding: EdgeInsets.all(isDesktop ? 2 : 5),
              child: row,
            ),
          ),
        ),
        MotionReveal(
          child: _error == null
              ? null
              : Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: InlineNotice(_error!),
                ),
        ),
      ],
    );
  }

  Widget _field(AppStrings s) => TextField(
    controller: _controller,
    focusNode: _focus,
    autofocus: _editing,
    readOnly: _busy,
    autocorrect: false,
    enableSuggestions: false,
    enableIMEPersonalizedLearning: false,
    style: isDesktop ? TextStyle(fontSize: AppTheme.actionFontSize) : null,
    maxLines: _editing ? 1 : 4,
    minLines: 1,
    textInputAction: TextInputAction.done,
    onEditingComplete: _submit,
    onChanged: (_) {
      if (_error != null) setState(() => _error = null);
    },
    decoration: InputDecoration(
      isDense: true,
      filled: false,
      contentPadding: EdgeInsets.symmetric(vertical: isDesktop ? 5 : 13),
      border: InputBorder.none,
      focusedBorder: InputBorder.none,
      enabledBorder: InputBorder.none,
      hintText: _editing ? s.wordEdit : s.wordHint,
      hintStyle: Theme.of(context).textTheme.bodyLarge?.copyWith(
        color: context.palette.muted,
        fontSize: isDesktop ? AppTheme.actionFontSize : null,
      ),
    ),
  );
}
