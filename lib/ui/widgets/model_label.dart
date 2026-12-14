import 'package:material_ui/material_ui.dart';

/// Keep model names compact while retaining the full label for touch and AT.
class ModelLabel extends StatelessWidget {
  const ModelLabel(this.name, {super.key, required this.style, this.modelId});

  final String name;
  final TextStyle? style;
  final String? modelId;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: modelId == null || modelId == name ? name : '$name\n$modelId',
    excludeFromSemantics: true,
    child: Text(
      name,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: style,
    ),
  );
}
