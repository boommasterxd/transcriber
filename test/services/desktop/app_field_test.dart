import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:transcriber/core/app_dictation_focus.dart';
import 'package:transcriber/core/l10n/app_strings.dart';
import 'package:transcriber/core/theme/app_theme.dart';
import 'package:transcriber/data/models/app_accent.dart';
import 'package:transcriber/services/desktop/desktop_dictation_platform.dart';
import 'package:transcriber/services/desktop/desktop_host.dart';
import 'package:transcriber/state/settings_controller.dart';
import 'package:transcriber/ui/widgets/app_search_bar.dart';

void main() {
  testWidgets(
    'dictating into search preserves both sides and rejects stale targets',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(DesktopHost.channel, (call) async {
        switch (call.method) {
          case 'validate':
            return true;
          case 'prepare':
            return AppDictationFocus.id;
          default:
            fail('Unexpected native call: ${call.method}');
        }
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(DesktopHost.channel, null),
      );
      final queries = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            stringsProvider.overrideWithValue(AppStrings.of(AppLanguage.en)),
          ],
          child: MaterialApp(
            theme: AppTheme.build(Brightness.dark, AppAccent.blue),
            home: Scaffold(
              body: AppSearchBar(
                hint: 'Search',
                query: 'abcd',
                onToggle: () {},
                onChanged: queries.add,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final controller = tester
          .widget<EditableText>(find.byType(EditableText))
          .controller;
      controller.selection = const TextSelection.collapsed(offset: 1);
      final take = DesktopDictationPlatform(
        AppDictationFocus.id,
        clipboard: false,
      );
      addTearDown(take.close);
      expect(await take.activate(), isTrue);
      final focus = tester
          .widget<EditableText>(find.byType(EditableText))
          .focusNode;
      focus.unfocus();
      await tester.pump();
      expect(AppDictationFocus.current, isNull);
      focus.requestFocus();
      await tester.pump();
      controller.selection = const TextSelection.collapsed(offset: 2);
      take.prepareInsertion(automatic: false);
      expect(await take.commitText(take.id, 'X'), isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      expect(queries, ['abXcd']);
      expect(controller.selection.baseOffset, 3);

      final next = DesktopDictationPlatform(
        AppDictationFocus.id,
        clipboard: false,
      );
      addTearDown(next.close);
      expect(await next.activate(), isTrue);
      next.prepareInsertion(automatic: false);
      controller.selection = const TextSelection.collapsed(offset: 1);
      controller.selection = const TextSelection.collapsed(offset: 3);
      await next.commitText(next.id, 'stale');
      expect(controller.text, 'abXcd');
      expect(next.takePendingText(), 'stale');
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 3,
      );
      expect(AppInsertion.capture(), isNull);
    },
  );
}
