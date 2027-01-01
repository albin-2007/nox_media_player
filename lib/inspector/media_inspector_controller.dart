import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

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
  final ValueNotifier<AudioBadgeInfo> badge =
      ValueNotifier<AudioBadgeInfo>(AudioBadgeInfo.empty);

  StreamSubscription<Track>? _trackSub;
  StreamSubscription<Tracks>? _tracksSub;
  Timer? _debounce;

  String _mpvCodecName = '';
  String _mpvCodecFormat = '';
  String _mpvAudioParams = '';
  String _sourceHint = '';

  AudioInspectorController(this.player);

  Future<void> init() async {
    _trackSub = player.stream.track.listen((_) => _scheduleRefresh());
    _tracksSub = player.stream.tracks.listen((_) => _scheduleRefresh());

    final platform = player.platform;
    if (platform is NativePlayer) {
      await platform.observeProperty('audio-codec-name', (value) async {
        _mpvCodecName = value;
        _scheduleRefresh();
      });
      await platform.observeProperty('audio-codec-format', (value) async {
        _mpvCodecFormat = value;
        _scheduleRefresh();
      });
      await platform.observeProperty('audio-params', (value) async {
        _mpvAudioParams = value;
        _scheduleRefresh();
      });
    }
  }

  void setSourceHint(String uriOrPath) {
    _sourceHint = uriOrPath.toLowerCase();
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 120), _refreshBadge);
  }

  Future<void> _refreshBadge() async {
    final activeTrack = player.state.track.audio;

    final platform = player.platform;
    if (platform is NativePlayer) {
      try {
        _mpvCodecName = await platform.getProperty('audio-codec-name');
        _mpvCodecFormat = await platform.getProperty('audio-codec-format');
        _mpvAudioParams = await platform.getProperty('audio-params');
      } catch (_) {}
    }

    badge.value = _resolveBadge(activeTrack);
  }

  AudioBadgeInfo _resolveBadge(AudioTrack? track) {
    if (track == null || track.id == 'no') {
      return AudioBadgeInfo.empty;
    }

    final combined = [
      track.codec ?? '',
      track.title ?? '',
      track.language ?? '',
      _mpvCodecName,
      _mpvCodecFormat,
      _mpvAudioParams,
    ].join(' ').toLowerCase();

    final channels = _extractChannels(track, _mpvAudioParams);
    final sampleRate = _extractSampleRate(_mpvAudioParams);

    if (combined.contains('atmos') ||
        combined.contains('joc') ||
        (combined.contains('truehd') && _sourceHint.contains('atmos'))) {
      return AudioBadgeInfo(
        label: 'DOLBY ATMOS',
        channels: channels,
        sampleRate: sampleRate,
        isSpatial: true,
        isLossless: combined.contains('truehd'),
      );
    }

    if (combined.contains('truehd') || combined.contains('mlp')) {
      return AudioBadgeInfo(
        label: 'DOLBY TRUEHD',
        channels: channels,
        sampleRate: sampleRate,
        isLossless: true,
      );
    }

    if (combined.contains('eac3') ||
        combined.contains('e-ac-3') ||
        combined.contains('dd+')) {
      return AudioBadgeInfo(
        label: 'DOLBY DIGITAL+',
        channels: channels,
        sampleRate: sampleRate,
      );
    }

    if (combined.contains('ac3') ||
        combined.contains('a52') ||
        combined.contains('dolby')) {
      return AudioBadgeInfo(
        label: 'DOLBY DIGITAL',
        channels: channels,
        sampleRate: sampleRate,
      );
    }

    if (combined.contains('dts:x') || combined.contains('dts-x')) {
      return AudioBadgeInfo(
        label: 'DTS:X',
        channels: channels,
        sampleRate: sampleRate,
        isSpatial: true,
        isLossless: true,
      );
    }

    if (combined.contains('dts-hd') ||
        combined.contains('dtshd') ||
        combined.contains('dts_hd')) {
      final isMa = combined.contains('ma') || combined.contains('master');
      return AudioBadgeInfo(
        label: isMa ? 'DTS-HD MA' : 'DTS-HD',
        channels: channels,
        sampleRate: sampleRate,
        isLossless: true,
      );
    }

    if (combined.contains('dts') || combined.contains('dca')) {
      return AudioBadgeInfo(
        label: 'DTS',
        channels: channels,
        sampleRate: sampleRate,
      );
    }

    final rawCodec = (_mpvCodecFormat.isNotEmpty
            ? _mpvCodecFormat
            : track.codec ?? 'PCM')
        .toUpperCase();

    return AudioBadgeInfo(
      label: rawCodec,
      channels: channels,
      sampleRate: sampleRate,
    );
  }

  String? _extractChannels(AudioTrack track, String mpvParams) {
    final chMatch = RegExp(r'channels=(\d+)').firstMatch(mpvParams);
    final count = chMatch != null
        ? int.tryParse(chMatch.group(1)!)
        : track.channelscount;

    return switch (count) {
      8 => '7.1',
      6 => '5.1',
      2 => '2.0',
      1 => '1.0',
      final n? when n > 0 => '${n}CH',
      _ => null,
    };
  }

  String? _extractSampleRate(String mpvParams) {
    final rateMatch = RegExp(r'samplerate=(\d+)').firstMatch(mpvParams);
    if (rateMatch == null) return null;
    final hz = int.tryParse(rateMatch.group(1)!);
    if (hz == null) return null;
    final khz = (hz / 1000).toStringAsFixed(hz % 1000 == 0 ? 0 : 1);
    return '${khz}kHz';
  }

  void dispose() {
    _debounce?.cancel();
    _trackSub?.cancel();
    _tracksSub?.cancel();
    badge.dispose();
  }
}

