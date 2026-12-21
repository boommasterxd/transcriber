import 'dart:convert';

import '../../core/l10n/app_strings.dart';
import '../../data/models/transcript_note.dart';

/// Share Markdown as text. Direct clipboard actions use the unmodified
/// transcript or selection and never pass through this formatter.
String noteShareText(TranscriptNote note, AppStrings strings) {
  final sections = <String>[];
  final title = _inline(note.title);
  if (title.isNotEmpty) {
    final origin = note.titleIsAiGenerated == true
        ? ' (${strings.aiGeneratedTitle})'
        : '';
    sections.add('**$title**$origin');
  }
  void section(String heading, String body) {
    if (body.isNotEmpty) sections.add('**$heading**\n\n$body');
  }

  if (note.hasOverview) {
    final gist = _paragraphs([note.gist]);
    final points = _numberedPoints(note.points);
    final tasks = _tasks(note.todos);
    final heading = note.hasAiGeneratedSummary
        ? strings.aiGeneratedSummary
        : strings.unknownSummaryOrigin;
    if (gist.isEmpty && (points.isNotEmpty || tasks.isNotEmpty)) {
      sections.add('**$heading**');
    } else {
      section(heading, gist);
    }
    section(strings.shPoints, points);
    section(strings.shActions, tasks);
  }
  section(
    strings.shTranscript,
    _paragraphs(note.transcript.map((line) => line.text)),
  );
  return sections.join('\n\n');
}

String _numberedPoints(List<String> points) {
  final items = <String>[];
  for (final point in points) {
    final text = _inline(point);
    if (text.isNotEmpty) items.add('${items.length + 1}. $text');
  }
  return items.join('\n');
}

String _tasks(List<TodoItem> tasks) {
  final items = <String>[];
  for (final task in tasks) {
    final text = _inline(task.text);
    if (text.isNotEmpty) items.add('- [${task.done ? 'x' : ' '}] $text');
  }
  return items.join('\n');
}

String _paragraphs(Iterable<String> values) => values
    .expand(LineSplitter.split)
    .map((line) => line.trim())
    .where((line) => line.isNotEmpty)
    .map(_literal)
    .join('\n\n');

String _inline(String value) => _literal(value.trim().replaceAll(_breaks, ' '));

final _breaks = RegExp(r'[\r\n]+');
// Treat filenames and model output as text. In particular, prevent embedded
// Markdown images, links and raw HTML from becoming active in a recipient.
final _markup = RegExp(r'[\\`*\[\]<>~]|\b_|_\b|^(?:#{1,6}|[-+])(?=\s)');

String _literal(String value) =>
    value.replaceAllMapped(_markup, (match) => '\\${match[0]}');
