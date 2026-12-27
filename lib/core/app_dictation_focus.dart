import 'package:flutter/widgets.dart';

/// Explicit opt-in for Transcriber's own search and dictionary editors.
/// Credential fields never use this focus node.
final class AppDictationFocus extends FocusNode {
  static const id = 'app';

  // Distinguish an empty workspace from a field that has not opted in.
  static bool get inEditor =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<EditableText>() !=
      null;

  static EditableTextState? get current {
    final node = FocusManager.instance.primaryFocus;
    if (node is! AppDictationFocus || !node.hasPrimaryFocus) return null;
    final editor = node.context?.findAncestorStateOfType<EditableTextState>();
    if (editor == null || !editor.mounted) return null;
    final field = editor.widget;
    if (field.focusNode != node || field.readOnly || field.obscureText) {
      return null;
    }
    final value = field.controller.value;
    if (!value.selection.isValid ||
        value.selection.end > value.text.length ||
        !value.composing.isCollapsed) {
      return null;
    }
    return editor;
  }
}

/// One local insertion. An edit, blur or caret move invalidates the target
/// even if focus or the caret later returns to its original position.
final class AppInsertion {
  AppInsertion._(EditableText field)
    : _focus = field.focusNode,
      _controller = field.controller {
    _focus.addListener(close);
    _controller.addListener(close);
  }

  final FocusNode _focus;
  final TextEditingController _controller;
  bool _closed = false;

  static AppInsertion? capture() {
    final editor = AppDictationFocus.current;
    return editor == null ? null : AppInsertion._(editor.widget);
  }

  bool insert(String text) {
    if (_closed || text.isEmpty) return false;
    close();
    final editor = AppDictationFocus.current;
    if (editor == null ||
        editor.widget.controller != _controller ||
        editor.widget.focusNode != _focus) {
      return false;
    }
    final value = _controller.value;
    final inserted = editor.widget.maxLines == 1
        ? text.replaceAll(RegExp(r'[\r\n]+'), ' ')
        : text;
    final next = value
        .replaced(value.selection, inserted)
        .copyWith(
          selection: TextSelection.collapsed(
            offset: value.selection.start + inserted.length,
          ),
        );
    editor.userUpdateTextEditingValue(next, SelectionChangedCause.keyboard);
    return true;
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _focus.removeListener(close);
    _controller.removeListener(close);
  }
}
