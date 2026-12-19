import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/app_dictation_focus.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/speech_preferences.dart';
import '../../../../state/settings_controller.dart';
import '../../../../state/speech_preferences_controller.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/motion_transition.dart';
import '../../../widgets/pill_input.dart';
import '../../../widgets/state_message.dart';

/// The keyboard action and the trailing button submit the same edit.
/// New entries keep focus so a list can be entered without reopening a sheet.
class WordEditor extends ConsumerStatefulWidget {
  const WordEditor({super.key, this.previous, required this.onDone});

  final String? previous;
  final VoidCallback onDone;

  @override
  ConsumerState<WordEditor> createState() => _WordEditorState();
}

class _WordEditorState extends ConsumerState<WordEditor> {
  late final _controller = _WordController(text: widget.previous);
  final _focus = AppDictationFocus();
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
      widget.onDone();
    } else {
      _controller.clear();
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final field = _field(s);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.enter): _submit,
            const SingleActivator(LogicalKeyboardKey.numpadEnter): _submit,
            if (!_busy)
              const SingleActivator(LogicalKeyboardKey.escape): widget.onDone,
          },
          child: _editing
              ? field
              : Row(
                  spacing: AppTheme.toolbarGap,
                  children: [
                    Expanded(child: field),
                    IconCircleButton(
                      icon: AppIcons.x,
                      semanticLabel: s.actionClose,
                      onTap: widget.onDone,
                    ),
                  ],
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

  Widget _field(AppStrings s) {
    final style = AppFields.text(context);
    final decoration = pillInput(
      context,
      hint: _editing ? s.wordEdit : null,
      leading: _editing
          ? fieldAction(
              tooltip: s.cancel,
              onPressed: _busy ? null : widget.onDone,
              icon: AppIcons.x,
            )
          : fieldIcon(AppIcons.bookOpen),
      trailing: fieldSubmit(
        context,
        tooltip: _editing ? s.shSave : s.wordAdd,
        loadingLabel: s.loading,
        onPressed: _busy ? null : _submit,
      ),
    );
    if (_editing) return _input(style, decoration);
    return TextFieldTapRegion(
      child: GestureDetector(
        excludeFromSemantics: true,
        onTap: _focus.requestFocus,
        child: ListenableBuilder(
          listenable: _focus,
          builder: (context, child) => InputDecorator(
            decoration: decoration,
            baseStyle: style,
            isFocused: _focus.hasFocus,
            textAlignVertical: AppFields.alignment,
            child: child,
          ),
          child: _terms(style, decoration.hintStyle, s.wordHint),
        ),
      ),
    );
  }

  // Only the text scrolls. Leave the book and submit button in their slots.
  Widget _terms(TextStyle? style, TextStyle? hintStyle, String hint) =>
      LayoutBuilder(
        builder: (context, bounds) => ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: bounds.maxWidth),
              child: IntrinsicWidth(
                child: _input(
                  style,
                  AppFields.embedded(
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: bounds.maxWidth),
                      child: Text(
                        hint,
                        style: hintStyle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _input(TextStyle? style, InputDecoration decoration) => TextField(
    controller: _controller,
    focusNode: _focus,
    autofocus: true,
    readOnly: _busy,
    autocorrect: false,
    enableSuggestions: false,
    enableIMEPersonalizedLearning: false,
    textAlignVertical: AppFields.alignment,
    style: style,
    maxLines: _editing ? 1 : null,
    minLines: 1,
    keyboardType: TextInputType.text,
    textInputAction: TextInputAction.done,
    onEditingComplete: _submit,
    onChanged: (_) {
      if (_error != null) setState(() => _error = null);
    },
    decoration: decoration,
  );
}

/// Flutter's single-line input formatter discards pasted line separators.
/// Keep them in the value, displaying one glyph per code unit for selection.
class _WordController extends TextEditingController {
  _WordController({super.text});
  static final _breaks = RegExp(r'[\r\n\u0085\u2028\u2029]');

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (!text.contains(_breaks)) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    return TextSpan(
      text: text.replaceAll('\r\n', ' ·').replaceAll(_breaks, '·'),
      style: style,
    );
  }
}
