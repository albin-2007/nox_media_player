import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import 'audio_inspector_controller.dart';
import 'badge_rules.dart';

class VideoBadgeInfo {
  final String? hdrLabel;
  final String? resolution;
  final String? fps;
  final String? codec;
  final bool isDolbyVision;
  final bool isHdr;

  const VideoBadgeInfo({
    this.hdrLabel,
    this.resolution,
    this.fps,
    this.codec,
    this.isDolbyVision = false,
    this.isHdr = false,
  });

  static const empty = VideoBadgeInfo();
}

class MediaInspectorController {
  final Player player;
  final AudioInspectorController audioInspector;

  final ValueNotifier<VideoBadgeInfo> videoBadge =
      ValueNotifier<VideoBadgeInfo>(VideoBadgeInfo.empty);

  StreamSubscription<VideoParams>? _videoParamsSub;
  Timer? _debounce;
  String _fileName = '';
  bool _disposed = false;

  MediaInspectorController(this.player, this.audioInspector);

  Future<void> init() async {
    await audioInspector.init();

    _videoParamsSub = player.stream.videoParams.listen(
      (_) => _scheduleRefresh(),
    );

    final platform = player.platform;
    if (platform is NativePlayer) {
      for (final name in [
        'video-codec',
        'video-params/gamma',
        'container-fps',
      ]) {
        await platform.observeProperty(name, (_) async => _scheduleRefresh());
      }
    }
  }

  void setSourceHint(String fileName) {
    _fileName = fileName;
    audioInspector.setSourceHint(fileName);
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    if (_disposed) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 140), _refreshVideoBadge);
  }

  Future<void> _refreshVideoBadge() async {
    final platform = player.platform;
    if (_disposed || platform is! NativePlayer) return;

    try {
      final codec = await platform.getProperty('video-codec');
      final gamma = await platform.getProperty('video-params/gamma');
      final primaries = await platform.getProperty('video-params/primaries');
      final peak = await platform.getProperty('video-params/sig-peak');
      final fps = await platform.getProperty('container-fps');
      // Empty on mpv builds that do not expose it; the file name is the fallback.
      final dovi = await platform.getProperty(
        'current-tracks/video/dolby-vision-profile',
      );
      if (_disposed) return;

      videoBadge.value = _resolveVideoBadge(
        params: player.state.videoParams,
        rawCodec: codec.toLowerCase(),
        gamma: gamma.toLowerCase(),
        primaries: primaries.toLowerCase(),
        peak: double.tryParse(peak) ?? 0,
        fps: double.tryParse(fps),
        dovi: dovi,
      );
    } catch (error) {
      debugPrint('Video badge refresh failed: $error');
    }
  }

  VideoBadgeInfo _resolveVideoBadge({
    required VideoParams params,
    required String rawCodec,
    required String gamma,
    required String primaries,
    required double peak,
    required double? fps,
    required String dovi,
  }) {
    if (rawCodec.isEmpty) return VideoBadgeInfo.empty;

    final resolution = resolutionLabel(params.w ?? 0, params.h ?? 0);

    final codec = rawCodec.contains('hevc') || rawCodec.contains('h265')
        ? 'HEVC'
        : rawCodec.contains('av1')
        ? 'AV1'
        : rawCodec.contains('h264') || rawCodec.contains('avc')
        ? 'H.264'
        : rawCodec.split(' ').first.toUpperCase();

    final isDolbyVision = dovi.isNotEmpty || nameSaysDolbyVision(_fileName);
    final isPq = gamma.contains('pq') || gamma.contains('smpte2084');
    final isHlg = gamma.contains('hlg') || gamma.contains('arib-std-b67');

    final String? hdr = isDolbyVision
        ? 'DOLBY VISION'
        : isPq && nameSaysHdr10Plus(_fileName)
        ? 'HDR10+'
        : isHlg
        ? 'HLG'
        : isPq || (primaries.contains('2020') && peak > 1.5)
        ? 'HDR10'
        : null;

    return VideoBadgeInfo(
      hdrLabel: hdr ?? (resolution != null ? 'SDR' : null),
      resolution: resolution,
      fps: fpsLabel(fps),
      codec: codec,
      isDolbyVision: isDolbyVision,
      isHdr: hdr != null,
    );
  }

  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    _videoParamsSub?.cancel();
    videoBadge.dispose();
  }
}

