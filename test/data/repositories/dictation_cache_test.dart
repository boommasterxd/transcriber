import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcriber/data/catalog/dictation_mode.dart';
import 'package:transcriber/data/catalog/dictation_plan.dart';
import 'package:transcriber/data/models/remote_provider.dart';
import 'package:transcriber/data/models/speech_preferences.dart';
import 'package:transcriber/data/repositories/dictation_cache.dart';
import 'package:transcriber/services/remote/provider_model_catalog.dart';

const _provider = RemoteProviderId.openai;
const _file = 'gpt-transcribe-2099';
const _partner = 'gpt-live-transcribe-2099';
const _hints = {_file: DictationHint(partner: _partner, revision: '71')};
DictationProfile _profile({bool pill = false}) => (
  language: 'de',
  cleanup: CleanupMode.automatic,
  pill: pill,
  vocabulary: false,
);

void main() {
  final cases = _CacheCases();
  setUp(cases.prepare);
  test(
    'a new revision invalidates even a late result for the previous one',
    cases.newRevision,
  );
  test(
    'key rotation protects against late catalog and feature writes',
    cases.keyRotation,
  );
  test(
    'only verified routes survive a restart and an expired listing',
    cases.restart,
  );
  test(
    'a different or removed alias cannot revive old confirmations',
    cases.changedAlias,
  );
  test(
    'a refusal supersedes older successes and expires independently',
    cases.refusedStream,
  );
  test(
    'a confirmed fallback does not retain an unproven alias',
    cases.confirmedFallback,
  );
  test(
    'large listings keep the selection and previous successes first',
    cases.largeCatalog,
  );
  test('a setup can finish just as the listing expires', cases.atExpiry);
  test('the oldest observation is replaced when full', cases.atCapacity);

  test('conflicting live siblings cannot choose an arbitrary endpoint', () {
    final catalog = ProviderModelCatalog.openAi([
      {'id': _file},
      {'id': _partner},
      {'id': 'gpt-transcribe-realtime-2099'},
      {'id': 'gpt-live-transcribe-2098'},
    ]);
    expect(catalog.dictation.keys, [_file]);
    expect(catalog.dictation[_file]!.partner, isNull);
  });
}

class _CacheCases {
  late DateTime now;
  late DictationCache cache;
  late DictationPlan plan;
  late DictationTarget target;

  Future<void> prepare() async {
    FlutterSecureStorage.setMockInitialValues({});
    now = DateTime.utc(2026, 1, 1);
    cache = DictationCache(const FlutterSecureStorage(), clock: () => now);
    await cache.catalog(_provider, _hints, '');
    plan = (await cache.read(_provider)).plan(_provider, _file, _profile());
    target = plan.candidates.first;
  }

  Future<void> newRevision() async {
    await cache.observe(plan, target, '', {
      DictationFeature.stream: Support.supported,
      DictationFeature.partial: Support.unsupported,
    });
    final current = await cache.read(_provider);
    expect(current.display(plan).mode, DictationMode.streaming);
    expect(
      current
          .display(current.plan(_provider, _file, _profile(pill: true)))
          .mode,
      DictationMode.pending,
    );
    expect((await cache.read(RemoteProviderId.google)).results, isEmpty);
    now = now.add(const Duration(hours: 1));
    final later = await cache.read(_provider);
    expect(later.read(plan, target, DictationFeature.partial), Support.unknown);
    expect(
      later.read(plan, target, DictationFeature.stream),
      Support.supported,
    );
    await cache.catalog(_provider, const {
      _file: DictationHint(partner: _partner, revision: '72'),
    }, '');
    await cache.observe(plan, target, '', {
      DictationFeature.stream: Support.supported,
    });
    final changed = await cache.read(_provider);
    expect(changed.results, isEmpty);
    expect(
      changed.display(changed.plan(_provider, _file, _profile())).mode,
      DictationMode.pending,
    );
    now = now.add(const Duration(hours: 24));
    final expired = await cache.read(_provider);
    expect(expired.hints, isEmpty);
    expect(expired.results, isEmpty);
  }

  Future<void> keyRotation() async {
    await cache.rotate(_provider, () async {});
    await cache.observe(plan, target, '', {
      DictationFeature.stream: Support.unsupported,
    });
    await cache.catalog(_provider, _hints, '');
    final reset = await cache.read(_provider);
    expect(reset.results, isEmpty);
    expect(reset.hints, isEmpty);
    expect(reset.epoch, isNotEmpty);
  }

  Future<void> restart() async {
    const listing = {
      ..._hints,
      'gpt-transcribe-other': DictationHint(
        partner: 'gpt-live-transcribe-other',
      ),
    };
    await cache.catalog(_provider, listing, '');
    await cache.observe(plan, target, '', {
      DictationFeature.stream: Support.supported,
      DictationFeature.continuous: Support.supported,
      DictationFeature.correction: Support.supported,
    });
    now = now.add(const Duration(days: 365));
    final reopened = DictationCache(
      const FlutterSecureStorage(),
      clock: () => now,
    );
    final restored = await reopened.read(_provider);
    expect(restored.catalogTime, isNull);
    expect(restored.hints.keys, [_file]);
    final saved = restored.plan(_provider, _file, _profile());
    expect(restored.display(saved), target);
    expect(
      restored.read(saved, target, DictationFeature.correction),
      Support.supported,
    );
    expect(
      restored.read(saved, target, DictationFeature.finalText),
      Support.unknown,
    );
    final pill = restored.plan(_provider, _file, _profile(pill: true));
    expect(restored.display(pill).mode, DictationMode.pending);
    await reopened.catalog(_provider, listing, '');
    expect((await reopened.read(_provider)).display(saved), target);
  }

  Future<void> changedAlias() async {
    await cache.observe(plan, target, '', {
      DictationFeature.stream: Support.supported,
    });
    await cache.catalog(_provider, const {
      _file: DictationHint(
        partner: 'gpt-realtime-transcribe-2099',
        revision: '71',
      ),
    }, '');
    await cache.observe(plan, target, '', {
      DictationFeature.stream: Support.supported,
    });
    await cache.catalog(_provider, _hints, '');
    expect((await cache.read(_provider)).results, isEmpty);
    await cache.observe(plan, target, '', {
      DictationFeature.stream: Support.supported,
    });
    await cache.catalog(_provider, const {}, '');
    expect((await cache.read(_provider)).results, isEmpty);
  }

  Future<void> refusedStream() async {
    await cache.observe(plan, target, '', {
      DictationFeature.stream: Support.supported,
      DictationFeature.continuous: Support.supported,
    });
    now = now.add(const Duration(days: 2));
    await cache.observe(plan, target, '', {
      DictationFeature.stream: Support.unsupported,
    });
    final refused = await cache.read(_provider);
    expect(refused.routes(plan).first.id, _file);
    expect(
      refused.read(plan, target, DictationFeature.continuous),
      Support.unknown,
    );
    now = now.add(const Duration(hours: 1));
    final retry = await cache.read(_provider);
    expect(retry.results, isEmpty);
    expect(retry.hints, isEmpty);
  }

  Future<void> confirmedFallback() async {
    final fallback = plan.candidates.elementAt(1);
    await cache.observe(plan, fallback, '', {
      DictationFeature.stream: Support.supported,
      DictationFeature.finalText: Support.supported,
    });
    now = now.add(const Duration(hours: 24));
    final restored = await cache.read(_provider);
    final saved = restored.plan(_provider, _file, _profile());
    expect(saved.hint, isNotNull);
    expect(saved.hint!.partner, isNull);
    expect(restored.display(saved), fallback);
  }

  Future<void> largeCatalog() async {
    final prefix = 'gpt-transcribe-${'x' * 170}';
    final selected = '$prefix-349';
    final listing = {
      for (var i = 0; i < 350; i++)
        '$prefix-$i': DictationHint(
          partner: '$prefix-live-$i',
          revision: 'r' * 600,
        ),
      ..._hints,
    };
    await cache.observe(plan, target, '', {
      DictationFeature.stream: Support.supported,
    });
    await cache.catalog(_provider, listing, '', selected: selected);
    final refreshed = await cache.read(_provider);
    expect(refreshed.hints.length, lessThanOrEqualTo(256));
    expect(refreshed.hints.keys, containsAll([_file, selected]));
    expect(
      refreshed.read(plan, target, DictationFeature.stream),
      Support.supported,
    );
  }

  Future<void> atExpiry() async {
    now = now.add(const Duration(hours: 24));
    expect((await cache.read(_provider)).hints, isEmpty);
    await cache.observe(plan, target, '', {
      DictationFeature.stream: Support.supported,
    });
    final restored = await cache.read(_provider);
    expect(restored.hints[_file]?.partner, _partner);
    expect(
      restored.read(plan, target, DictationFeature.stream),
      Support.supported,
    );
  }

  Future<void> atCapacity() async {
    final listing = {
      for (var i = 0; i < 49; i++)
        '$_file-$i': DictationHint(partner: '$_partner-$i'),
    };
    await cache.catalog(_provider, listing, '');
    final original = await cache.read(_provider);
    for (final id in listing.keys) {
      final item = original.plan(_provider, id, _profile());
      await cache.observe(item, item.candidates.first, '', {
        DictationFeature.stream: Support.supported,
      });
    }
    now = now.add(const Duration(days: 2));
    final restored = await cache.read(_provider);
    expect(restored.results, hasLength(48));
    expect(restored.hints.keys, listing.keys.skip(1));
  }
}
