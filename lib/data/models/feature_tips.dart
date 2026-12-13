enum FeatureTip { pill, keyboard, summary, dictionary, cleanup }

/// Local, time-based rotation. There is no remote targeting or usage tracking.
class FeatureTips {
  const FeatureTips({
    this.enabled = true,
    this.hidden = const {},
    this.last,
    this.shownAt,
  });

  final bool enabled;
  final Set<FeatureTip> hidden;
  final FeatureTip? last;
  final DateTime? shownAt;

  bool due(DateTime now) {
    final shown = shownAt;
    return enabled &&
        (shown == null ||
            shown.isAfter(now) ||
            now.difference(shown).inDays >= 7);
  }

  FeatureTip? next(Set<FeatureTip> available) {
    const order = FeatureTip.values;
    final start = (last?.index ?? -1) + 1;
    for (var i = 0; i < order.length; i++) {
      final tip = order[(start + i) % order.length];
      if (available.contains(tip) && !hidden.contains(tip)) return tip;
    }
    return null;
  }

  FeatureTips shown(FeatureTip tip, DateTime now) =>
      FeatureTips(enabled: enabled, hidden: hidden, last: tip, shownAt: now);

  FeatureTips toggle(bool on, [FeatureTip? tip]) {
    final updated = {...hidden};
    if (tip != null) {
      if (on) {
        updated.remove(tip);
      } else {
        updated.add(tip);
      }
    }
    return FeatureTips(
      enabled: tip == null ? on : enabled,
      hidden: updated,
      last: last,
      shownAt: shownAt,
    );
  }

  List<String> toList() => [
    if (!enabled) 'off',
    for (final tip in hidden) tip.name,
    if (last != null) 'last=${last!.name}',
    if (shownAt != null) shownAt!.toUtc().toIso8601String(),
  ];

  factory FeatureTips.fromList(List<String> stored) {
    const values = FeatureTip.values;
    return FeatureTips(
      enabled: !stored.contains('off'),
      hidden: values.where((tip) => stored.contains(tip.name)).toSet(),
      last: values
          .where((tip) => stored.contains('last=${tip.name}'))
          .firstOrNull,
      shownAt: stored.isEmpty ? null : DateTime.tryParse(stored.last),
    );
  }
}
