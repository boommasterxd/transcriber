import 'package:flutter/widgets.dart';

/// Sizes a slot from the same typography and constraints as its final content.
/// Use only passive layout samples, never a second editor or data subscriber.
class ReservedSpace extends StatelessWidget {
  const ReservedSpace({
    super.key,
    required this.sample,
    required this.child,
    this.alignment = Alignment.center,
  });

  final Widget sample;
  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: alignment,
    children: [
      Visibility(
        visible: false,
        maintainSize: true,
        maintainState: true,
        maintainAnimation: true,
        child: sample,
      ),
      child,
    ],
  );
}
