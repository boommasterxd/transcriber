import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/audio/playback_levels.dart';
import 'voice_level.dart';

/// Repaint just the ribbon between media position events. Never advance the
/// player itself, or keep guessing if the decoder has stopped reporting time.
final class PlaybackMeter extends ValueNotifier<double> {
  PlaybackMeter(TickerProvider vsync) : super(1) {
    _ticker = vsync.createTicker(_tick);
  }

  late final Ticker _ticker;
  PlaybackLevels? _source;
  Duration? _position;
  Duration _anchor = Duration.zero;
  Duration _start = Duration.zero;
  double _from = 1;
  double _target = 1;

  void update(PlaybackLevels? source, {required bool playing}) {
    if (_source != source) {
      _ticker.stop();
      _source?.suspend();
      _source = source;
      value = 1;
    }
    if (!playing || source == null || source.unavailable) {
      _ticker.stop();
      source?.suspend();
      if (source == null || source.position == Duration.zero) value = 1;
    } else if (!_ticker.isActive) {
      _position = null;
      _from = _target = value;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    final source = _source!;
    if (source.unavailable) {
      _ticker.stop();
      value = 1;
      return;
    }
    if (_position != source.position) {
      _position = source.position;
      _anchor = elapsed;
    }
    // The slowest native position stream normally reports every 200 ms.
    final offset = elapsed - _anchor;
    const limit = Duration(milliseconds: 200);
    final level = source.at(
      source.position + (offset > limit ? limit : offset),
    );
    if (level != null) {
      _follow(voiceAmplitude(level, peak: compactVoicePeak), elapsed);
    }
  }

  void _follow(double next, Duration elapsed) {
    if (_from != _target) {
      final duration = voiceResponse(_from, _target);
      final t = (elapsed - _start).inMicroseconds / duration.inMicroseconds;
      value = t >= 1
          ? _target
          : _from + (_target - _from) * Curves.easeOut.transform(t);
      if (t >= 1) _from = _target;
    }
    if (next != _target) {
      _from = value;
      _target = next;
      _start = elapsed;
    }
  }

  @override
  void dispose() {
    _source?.suspend();
    _ticker.dispose();
    super.dispose();
  }
}
