import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/platform.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_palette.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/transcript_note.dart';
import '../../../widgets/todo_tile.dart';

class NoteOverview extends StatelessWidget {
  const NoteOverview({
    super.key,
    required this.note,
    required this.strings,
    required this.onToggle,
    required this.opacity,
  });

  final TranscriptNote note;
  final AppStrings strings;
  final ValueChanged<int>? onToggle;
  final Animation<double> opacity;

  @override
  Widget build(BuildContext context) {
    final ai = note.hasAiGeneratedSummary;
    final todos = note.todos;
    final sections = <Widget>[
      if (note.gist.isNotEmpty)
        NoteSummary(
          label: ai ? strings.aiGeneratedSummary : strings.unknownSummaryOrigin,
          text: note.gist,
          generated: ai,
        ),
      if (note.points.isNotEmpty) ...[
        NoteHeading(ai ? strings.aiGeneratedPoints : strings.shPoints),
        NoteKeyPoints(points: note.points),
        const SliverToBoxAdapter(child: SizedBox(height: 10)),
      ],
      if (todos.isNotEmpty) ...[
        NoteHeading(
          ai ? strings.aiGeneratedActions : strings.shActions,
          counter: onToggle == null
              ? null
              : '${todos.where((item) => item.done).length} / ${todos.length}',
        ),
        NoteTodos(todos: todos, onToggle: onToggle),
      ],
    ];
    return SliverFadeTransition(
      opacity: opacity,
      sliver: SliverMainAxisGroup(slivers: sections),
    );
  }
}

class NoteSummary extends StatelessWidget {
  const NoteSummary({
    super.key,
    required this.label,
    required this.text,
    required this.generated,
  });

  final String label;
  final String text;
  final bool generated;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final type = Theme.of(context).textTheme;
    return SliverToBoxAdapter(
      child: Container(
        padding: EdgeInsets.all(isDesktop ? 15 : 19),
        margin: EdgeInsets.only(bottom: isDesktop ? 18 : 24),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [p.accentSoft, p.surface],
          ),
          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Row(
                children: [
                  Icon(
                    generated ? AppIcons.sparkles : AppIcons.notebookText,
                    color: p.accentDeep,
                    size: 19,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: type.titleSmall?.copyWith(
                        color: p.accentDeep,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(text, style: type.bodyLarge?.copyWith(color: p.ink)),
          ],
        ),
      ),
    );
  }
}

class NoteHeading extends StatelessWidget {
  const NoteHeading(this.label, {super.key, this.counter});
  final String label;
  final String? counter;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Padding(
      padding: EdgeInsets.fromLTRB(2, 0, 2, isDesktop ? 9 : 13),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (counter != null)
              Text(
                counter!,
                style: AppTheme.mono(color: context.palette.muted, size: 14),
              ),
          ],
        ),
      ),
    ),
  );
}

class NoteKeyPoints extends StatelessWidget {
  const NoteKeyPoints({super.key, required this.points});
  final List<String> points;

  @override
  Widget build(BuildContext context) => SliverList.builder(
    itemCount: points.length,
    itemBuilder: (_, index) =>
        _NoteBullet(text: points[index], number: index + 1),
  );
}

class NoteTodos extends StatelessWidget {
  const NoteTodos({super.key, required this.todos, this.onToggle});
  final List<TodoItem> todos;
  final ValueChanged<int>? onToggle;

  @override
  Widget build(BuildContext context) => SliverList.builder(
    itemCount: todos.length,
    itemBuilder: (context, index) {
      final todo = todos[index];
      final toggle = onToggle;
      if (toggle == null) return _NoteBullet(text: todo.text);
      return Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: TodoTile(
          text: todo.text,
          done: todo.done,
          onToggle: () => toggle(index),
        ),
      );
    },
  );
}

class _NoteBullet extends StatelessWidget {
  const _NoteBullet({required this.text, this.number});
  final String text;
  final int? number;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Container(
              constraints: const BoxConstraints(minWidth: 25, minHeight: 25),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: palette.accentSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: number == null
                  ? Icon(
                      AppIcons.cornerDownRight,
                      color: palette.accentDeep,
                      size: 15,
                    )
                  : Text(
                      '$number',
                      style: AppTheme.mono(color: palette.accentDeep, size: 13),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
          ),
        ],
      ),
    );
  }
}
