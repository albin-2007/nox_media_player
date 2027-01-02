import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import 'badge_rules.dart';

class AudioBadgeInfo {
  final String label;
  final String? channels;
  final String? sampleRate;
  final bool isSpatial;
  final bool isLossless;

  const AudioBadgeInfo({
    required this.label,
    this.channels,
    this.sampleRate,
    this.isSpatial = false,
    this.isLossless = false,
  });

  static const empty = AudioBadgeInfo(label: 'NO AUDIO');
}

class AudioInspectorController {
  final Player player;
  final ValueNotifier<AudioBadgeInfo> badge = ValueNotifier<AudioBadgeInfo>(
    AudioBadgeInfo.empty,
  );

  StreamSubscription<Track>? _trackSub;
  StreamSubscription<Tracks>? _tracksSub;
  Timer? _debounce;

  String _fileName = '';
  bool _disposed = false;

  AudioInspectorController(this.player);

  Future<void> init() async {
    _trackSub = player.stream.track.listen((_) => _scheduleRefresh());
    _tracksSub = player.stream.tracks.listen((_) => _scheduleRefresh());

    final platform = player.platform;
    if (platform is NativePlayer) {
      for (final name in ['audio-codec-name', 'audio-params/channel-count']) {
        await platform.observeProperty(name, (_) async => _scheduleRefresh());
      }
    }
  }

  void setSourceHint(String fileName) {
    _fileName = fileName;
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    if (_disposed) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 120), _refreshBadge);
  }

  Future<void> _refreshBadge() async {
    final platform = player.platform;
    if (_disposed || platform is! NativePlayer) return;

    try {
      // These describe the track that is actually playing.
      final codec = await platform.getProperty('audio-codec-name');
      final profile = await platform.getProperty(
        'current-tracks/audio/codec-profile',
      );
      final title = await platform.getProperty('current-tracks/audio/title');
      final channels = await platform.getProperty('audio-params/channel-count');
      final rate = await platform.getProperty('audio-params/samplerate');
      if (_disposed) return;

      if (codec.isEmpty) {
        badge.value = AudioBadgeInfo.empty;
        return;
      }

      final format = audioFormat(
        codec: codec,
        profile: profile,
        title: title,
        fileName: _fileName,
      );
      badge.value = AudioBadgeInfo(
        label: format.label,
        channels: channelLabel(int.tryParse(channels)),
        sampleRate: sampleRateLabel(int.tryParse(rate)),
        isSpatial: format.isSpatial,
        isLossless: format.isLossless,
      );
    } catch (error) {
      debugPrint('Audio badge refresh failed: $error');
    }
  }

  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _trackSub?.cancel();
    _tracksSub?.cancel();
    badge.dispose();
  }
}

