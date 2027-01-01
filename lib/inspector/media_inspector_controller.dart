import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'audio_inspector_controller.dart';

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
  StreamSubscription<double>? _fpsSub;
  Timer? _debounce;

  String _mpvVideoCodec = '';
  String _mpvGamma = '';
  String _mpvPrimaries = '';
  String _mpvHdrPeak = '';
  String _mpvDovi = '';
  String _sourceHint = '';

  MediaInspectorController(this.player, this.audioInspector);

  Future<void> init() async {
    await audioInspector.init();

    _videoParamsSub = player.stream.videoParams.listen((_) => _scheduleRefresh());
    _fpsSub = player.stream.rate.listen((_) => _scheduleRefresh());

    final platform = player.platform;
    if (platform is NativePlayer) {
      await platform.observeProperty('video-codec', (value) async {
        _mpvVideoCodec = value;
        _scheduleRefresh();
      });
      await platform.observeProperty('video-params/gamma', (value) async {
        _mpvGamma = value;
        _scheduleRefresh();
      });
      await platform.observeProperty('video-params/primaries', (value) async {
        _mpvPrimaries = value;
        _scheduleRefresh();
      });
      await platform.observeProperty('video-params/sig-peak', (value) async {
        _mpvHdrPeak = value;
        _scheduleRefresh();
      });
      await platform.observeProperty('dovi-profile', (value) async {
        _mpvDovi = value;
        _scheduleRefresh();
      });
    }
  }

  void setSourceHint(String uriOrPath) {
    _sourceHint = uriOrPath.toLowerCase();
    audioInspector.setSourceHint(uriOrPath);
    _scheduleRefresh();
  }

  void _scheduleRefresh() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 140), _refreshVideoBadge);
  }

  Future<void> _refreshVideoBadge() async {
    final params = player.state.videoParams;
    final platform = player.platform;

    if (platform is NativePlayer) {
      try {
        _mpvVideoCodec = await platform.getProperty('video-codec');
        _mpvGamma = await platform.getProperty('video-params/gamma');
        _mpvPrimaries = await platform.getProperty('video-params/primaries');
        _mpvHdrPeak = await platform.getProperty('video-params/sig-peak');
        _mpvDovi = await platform.getProperty('dovi-profile');
      } catch (_) {}
    }

    videoBadge.value = _resolveVideoBadge(params);
  }

  VideoBadgeInfo _resolveVideoBadge(VideoParams params) {
    final w = params.w ?? 0;
    final h = params.h ?? 0;

    final resolution = switch (h) {
      >= 4320 => '8K',
      >= 2160 => '4K',
      >= 1440 => '1440P',
      >= 1080 => '1080P',
      >= 720 => '720P',
      > 0 => '${h}P',
      _ => (w >= 3840 ? '4K' : null),
    };

    final fpsVal = player.state.rate;
    final fps = (fpsVal > 0 && fpsVal != 1.0) ? null : _extractFpsFromTrack();

    final rawCodec = (_mpvVideoCodec.isNotEmpty
            ? _mpvVideoCodec
            : player.state.track.video.codec ?? '')
        .toLowerCase();

    final codec = rawCodec.contains('hevc') || rawCodec.contains('h265')
        ? 'HEVC'
        : rawCodec.contains('av1')
            ? 'AV1'
            : rawCodec.contains('h264') || rawCodec.contains('avc')
                ? 'H.264'
                : rawCodec.isNotEmpty
                    ? rawCodec.toUpperCase()
                    : null;

    final gamma = _mpvGamma.toLowerCase();
    final primaries = _mpvPrimaries.toLowerCase();
    final peak = double.tryParse(_mpvHdrPeak) ?? 0;
    final hasDovi = (_mpvDovi.isNotEmpty && _mpvDovi != 'no') ||
        _sourceHint.contains('dv') ||
        _sourceHint.contains('dovi') ||
        _sourceHint.contains('dolby.vision');

    if (hasDovi) {
      return VideoBadgeInfo(
        hdrLabel: 'DOLBY VISION',
        resolution: resolution,
        fps: fps,
        codec: codec,
        isDolbyVision: true,
        isHdr: true,
      );
    }

    final isPq = gamma.contains('pq') || gamma.contains('smpte2084');
    if (isPq && (_sourceHint.contains('hdr10+') || _sourceHint.contains('hdr10plus'))) {
      return VideoBadgeInfo(
        hdrLabel: 'HDR10+',
        resolution: resolution,
        fps: fps,
        codec: codec,
        isHdr: true,
      );
    }

    if (isPq || (primaries.contains('2020') && peak > 1.5)) {
      return VideoBadgeInfo(
        hdrLabel: 'HDR10',
        resolution: resolution,
        fps: fps,
        codec: codec,
        isHdr: true,
      );
    }

    if (gamma.contains('hlg') || gamma.contains('arib-std-b67')) {
      return VideoBadgeInfo(
        hdrLabel: 'HLG',
        resolution: resolution,
        fps: fps,
        codec: codec,
        isHdr: true,
      );
    }

    return VideoBadgeInfo(
      hdrLabel: resolution != null ? 'SDR' : null,
      resolution: resolution,
      fps: fps,
      codec: codec,
    );
  }

  String? _extractFpsFromTrack() {
    final fps = player.state.track.video.fps;
    if (fps == null || fps <= 0) return null;
    final rounded = fps.round();
    if ((fps - rounded).abs() < 0.25) return '${rounded}FPS';
    return '${fps.toStringAsFixed(1)}FPS';
  }

  void dispose() {
    _debounce?.cancel();
    _videoParamsSub?.cancel();
    _fpsSub?.cancel();
    videoBadge.dispose();
  }
}
