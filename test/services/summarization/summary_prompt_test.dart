import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/services/summarization/summary_prompt.dart';

void main() {
  test('bounds fields and lists in large model output', () async {
    final title = 'ä' * 150;
    final item = '😀' * 1500;
    final output = jsonEncode({
      'title': title,
      'gist': 'g' * 2000,
      'points': [42, '', ...List.filled(20, item)],
      'todos': List.filled(20, 'task'),
    });
    final summary = await SummaryPrompt.parse(output, fallbackTitle: 'Draft');

    expect(summary.title, 'ä' * 120);
    expect(summary.gist, 'g' * 1200);
    expect(summary.points, List.filled(12, '😀' * 300));
    expect(summary.todos, List.filled(12, 'task'));
  });
}
