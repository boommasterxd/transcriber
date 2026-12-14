part of 'dictation_controller.dart';

extension _DictationNegotiation on DictationController {
  Future<void> _displayIdle(AppSettings settings, int revision) async {
    final provider = settings.asrProvider;
    final id = settings.asrModelId(provider);
    try {
      final (evidence, preferences) = await (
        _settingsRepository.dictationCache.read(provider),
        _settingsRepository.speechPreferences(),
      ).wait;
      if (_disposed || _state.isActive || revision != _idleRevision) return;
      final plan = evidence.plan(
        provider,
        id,
        LiveDictationModelCatalog.profile(
          settings,
          preferences,
          pill: _appendConfirmed,
        ),
      );
      _showTarget(provider, evidence.display(plan));
    } catch (_) {
      if (_disposed || _state.isActive || revision != _idleRevision) return;
      _showTarget(provider, (
        id: id,
        mode: DictationMode.pending,
        smart: false,
      ));
    }
  }

  void _showTarget(RemoteProviderId provider, DictationTarget target) {
    if (_state.provider == provider &&
        _state.modelId == target.id &&
        _state.mode == target.mode) {
      return;
    }
    _setState(
      _state.copyWith(
        selection: DictationModelSelection(
          provider: provider,
          modelId: target.id,
          delivery: target.mode,
        ),
      ),
    );
  }

  /// This is the only fallback boundary. Nothing has started recording yet.
  /// A reconnect always reuses the already negotiated configuration.
  Future<void> _negotiate(
    LiveTranscriptionConfig request,
    String sessionId,
    int generation,
  ) async {
    _idleRevision++;
    final provider = request.provider;
    final lease = DictationLease.acquire('transcriber.setup.${provider.id}');
    if (lease == null) throw const LiveConnectionException('connection_failed');
    bool current() => _ownsSession(sessionId, generation);
    try {
      final evidence = await _evidence(request, current);
      if (!current()) return;
      final plan = evidence.plan(provider, request.fileId, request.profile);
      if (!plan.documented(evidence.routes(plan).first)) {
        await _checkDestination(request);
      }
      for (final route in evidence.routes(plan)) {
        if (!current()) return;
        final attempt = _Negotiation(plan, evidence, current, sessionId);
        if (!await _tryRoute(request, route, attempt)) continue;
        if (!current()) return;
        await _checkDestination(request);
        if (!current()) return;
        _showTarget(provider, evidence.effective(plan, _config!.target!));
        return;
      }
    } finally {
      lease.release();
    }
  }

  Future<void> _checkDestination(LiveTranscriptionConfig request) async {
    final (settings, key) = await (
      _settingsRepository.load(),
      _settingsRepository.apiKey(request.provider),
    ).wait;
    if (settings.asrProvider != request.provider ||
        settings.asrModelId(request.provider) != request.fileId ||
        key?.trim() != request.apiKey) {
      throw const LiveConnectionException('configuration_rejected');
    }
  }

  Future<DictationEvidence> _evidence(
    LiveTranscriptionConfig config,
    bool Function() current,
  ) async {
    final provider = config.provider;
    final id = config.fileId;
    final cache = _settingsRepository.dictationCache;
    final evidence = await cache.read(provider);
    if (!current() ||
        evidence.hints.containsKey(id) ||
        DictationMode.forModel(provider, id).streamsAudio) {
      return evidence;
    }
    final supported = provider == RemoteProviderId.openai
        ? ProviderModelCapabilities.isOpenAiTranscriptionModel(id)
        : ProviderModelCapabilities.isGeminiTranscriptionModel(id, const {
            'generateContent',
          });
    if (!supported) throw const LiveConnectionException('model_unavailable');
    if (provider == RemoteProviderId.openai &&
        (id == 'gpt-audio' || id == 'gpt-audio-mini')) {
      return evidence;
    }

    // An already selected model can outlive the main engine's catalog.
    // No extra request is made on a warm cache or for documented pairs.
    final client = _catalogClient = RemoteClientFactory.create(
      provider,
      config.apiKey,
    );
    try {
      final catalog = await client.loadModelCatalog().timeout(
        const Duration(seconds: 5),
      );
      if (!current()) return evidence;
      if (!catalog.dictation.containsKey(id)) {
        throw const LiveConnectionException('model_unavailable');
      }
      try {
        await cache.catalog(
          provider,
          catalog.dictation,
          evidence.epoch,
          selected: id,
        );
      } catch (_) {
        // A missing optional cache cannot change the active transport.
      }
      return evidence.withCatalog(provider, catalog.dictation, DateTime.now());
    } finally {
      if (identical(client, _catalogClient)) {
        _catalogClient = null;
        client.close();
      }
    }
  }

  Future<bool> _tryRoute(
    LiveTranscriptionConfig request,
    DictationTarget route,
    _Negotiation attempt,
  ) async {
    final plan = attempt.plan;
    final evidence = attempt.evidence;
    var target = route;
    while (attempt.current()) {
      final inspect =
          !plan.documented(target) &&
          evidence.read(plan, target, DictationFeature.stream) ==
              Support.unknown;
      try {
        return await _openRoute(request, target, attempt, inspect);
      } on LiveConnectionException catch (error) {
        if (!attempt.current()) return false;
        final feature = _refusedFeature(error.code, target);
        if (feature == null) rethrow;
        await _disconnectClient();
        if (!attempt.current()) return false;
        await _storeResult(attempt, target, feature, Support.unsupported);
        if (feature == DictationFeature.stream) return false;
        target = (
          id: target.id,
          mode: feature == DictationFeature.lowDelay
              ? DictationMode.turns
              : target.mode,
          smart: feature == DictationFeature.smartMode ? false : target.smart,
        );
      }
    }
    return false;
  }

  Future<bool> _openRoute(
    LiveTranscriptionConfig request,
    DictationTarget target,
    _Negotiation attempt,
    bool inspect,
  ) async {
    final seen = <DictationFeature>{};
    void record(DictationFeature feature) {
      if (!attempt.current() || !seen.add(feature)) return;
      if (feature == DictationFeature.continuous && !_appendConfirmed) {
        _showTarget(request.provider, (
          id: target.id,
          mode: DictationMode.live,
          smart: target.smart,
        ));
      } else if (feature == DictationFeature.finalText &&
          _state.mode == DictationMode.streaming) {
        _showTarget(request.provider, (
          id: target.id,
          mode: DictationMode.turns,
          smart: target.smart,
        ));
      }
      unawaited(_storeResult(attempt, target, feature, Support.supported));
    }

    _config = request.resolve(target, inspect: inspect, record: record);
    await _connect(attempt.sessionId);
    if (!attempt.current()) return false;
    if (!target.mode.streamsAudio) return true;
    await _storeResult(
      attempt,
      target,
      DictationFeature.stream,
      Support.supported,
    );
    if (!inspect || request.speech.words.isEmpty) return true;
    // A real personalized session is opened only after neutral acceptance.
    if (!attempt.current()) return false;
    await _disconnectClient();
    if (!attempt.current()) return false;
    await _checkDestination(request);
    if (!attempt.current()) return false;
    _config = request.resolve(target, inspect: false, record: record);
    await _connect(attempt.sessionId);
    return true;
  }

  DictationFeature? _refusedFeature(String code, DictationTarget route) =>
      switch (code) {
        'unsupported_stream' when route.mode.streamsAudio =>
          DictationFeature.stream,
        'unsupported_smart' when route.smart => DictationFeature.smartMode,
        'unsupported_delay' when route.mode == DictationMode.live =>
          DictationFeature.lowDelay,
        _ => null,
      };

  Future<void> _storeResult(
    _Negotiation attempt,
    DictationTarget target,
    DictationFeature feature,
    Support result,
  ) async {
    if (result == Support.supported &&
        attempt.evidence.read(attempt.plan, target, feature) == result) {
      return;
    }
    try {
      await _settingsRepository.dictationCache.observe(
        attempt.plan,
        target,
        attempt.evidence.epoch,
        {feature: result},
      );
    } catch (_) {
      // A cache write must not interrupt a valid session.
    }
  }
}

final class _Negotiation {
  const _Negotiation(this.plan, this.evidence, this.current, this.sessionId);
  final DictationPlan plan;
  final DictationEvidence evidence;
  final bool Function() current;
  final String sessionId;
}
