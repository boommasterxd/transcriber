import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/feature_tips.dart';
import '../data/repositories/feature_tip_repository.dart';

final featureTipsProvider =
    AsyncNotifierProvider<FeatureTipsController, FeatureTips>(
      FeatureTipsController.new,
    );

class FeatureTipsController extends AsyncNotifier<FeatureTips> {
  final _repository = FeatureTipRepository();
  Future<void> _writes = Future.value();

  Future<void> get pendingWrites => _writes;

  @override
  Future<FeatureTips> build() => _repository.load();

  void markShown(FeatureTip tip) {
    final current = state.asData?.value;
    final now = DateTime.now();
    if (current != null && current.due(now) && !current.hidden.contains(tip)) {
      _save(current.shown(tip, now));
    }
  }

  void toggle(bool enabled, [FeatureTip? tip]) {
    final current = state.asData?.value;
    if (current != null) _save(current.toggle(enabled, tip));
  }

  void _save(FeatureTips next) {
    state = AsyncData(next);
    _writes = _writes.then((_) => _repository.save(next)).catchError((
      Object error,
      StackTrace stack,
    ) {
      if (ref.mounted && identical(state.asData?.value, next)) {
        state = AsyncError<FeatureTips>(error, stack);
      }
    });
  }
}
