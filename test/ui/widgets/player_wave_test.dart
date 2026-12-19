import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transcriber/core/theme/app_accent.dart';
import 'package:transcriber/core/theme/app_theme.dart';
import 'package:transcriber/ui/widgets/waveforms.dart';

void main() {
  testWidgets('the focused waveform accepts consecutive keyboard seeks', (
    tester,
  ) async {
    var position = .25;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(Brightness.light, AppAccent.values.first),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => PlayerWave(
              progress: position,
              playing: true,
              semantics: (
                label: 'Playback position',
                format: (value) => '${(value * 60).round()} s',
              ),
              onSeek: (value) => setState(() => position = value),
            ),
          ),
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    final firstSeek = position;
    expect(firstSeek, greaterThan(.25));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(position, greaterThan(firstSeek));
  });
}
