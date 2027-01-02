/// Pure detection rules for the media badges (no Flutter imports).
library;

bool _hasWord(String text, String pattern) => RegExp(
  '(^|[^a-z0-9])($pattern)(\$|[^a-z0-9])',
  caseSensitive: false,
).hasMatch(text);

bool nameSaysDolbyVision(String name) =>
    _hasWord(name, r'dv|dovi|dolby[ ._-]?vision');

bool nameSaysHdr10Plus(String name) => _hasWord(name, r'hdr10(\+|plus)');

String? resolutionLabel(int w, int h) {
  // Width matters too: a 3840x1600 widescreen film is still 4K.
  if (w >= 7680 || h >= 4320) return '8K';
  if (w >= 3840 || h >= 2160) return '4K';
  if (w >= 2560 || h >= 1440) return '1440P';
  if (w >= 1920 || h >= 1080) return '1080P';
  if (w >= 1280 || h >= 720) return '720P';
  return h > 0 ? '${h}P' : null;
}

String? fpsLabel(double? fps) {
  if (fps == null || fps <= 0) return null;
  final rounded = fps.round();
  // 23.976 must stay distinct from 24.
  if ((fps - rounded).abs() < 0.01) return '${rounded}FPS';
  return '${fps.toStringAsFixed(3)}FPS';
}

String? channelLabel(int? count) => switch (count) {
  8 => '7.1',
  6 => '5.1',
  2 => '2.0',
  1 => '1.0',
  final n? when n > 0 => '${n}CH',
  _ => null,
};

String? sampleRateLabel(int? hz) {
  if (hz == null || hz <= 0) return null;
  return '${(hz / 1000).toStringAsFixed(hz % 1000 == 0 ? 0 : 1)}kHz';
}

class AudioFormat {
  final String label;
  final bool isSpatial;
  final bool isLossless;

  const AudioFormat(
    this.label, {
    this.isSpatial = false,
    this.isLossless = false,
  });
}

AudioFormat audioFormat({
  required String codec,
  String profile = '',
  String title = '',
  String fileName = '',
}) {
  final c = codec.toLowerCase();
  final details = '$profile $title'.toLowerCase();
  final isTrueHd = c == 'truehd' || c == 'mlp';
  final isEac3 = c == 'eac3';

  // A file name alone only counts for codecs that can carry Atmos.
  if (_hasWord(details, 'atmos|joc') ||
      ((isTrueHd || isEac3) && _hasWord(fileName, 'atmos'))) {
    return AudioFormat('DOLBY ATMOS', isSpatial: true, isLossless: isTrueHd);
  }
  if (isTrueHd) return const AudioFormat('DOLBY TRUEHD', isLossless: true);
  if (isEac3) return const AudioFormat('DOLBY DIGITAL+');
  if (c == 'ac3') return const AudioFormat('DOLBY DIGITAL');

  if (c.startsWith('dts') || c == 'dca') {
    if (_hasWord(details, r'dts[:-]x')) {
      return const AudioFormat('DTS:X', isSpatial: true, isLossless: true);
    }
    if (_hasWord(details, r'dts[-_ ]?hd[-_ ]?(ma|master)')) {
      return const AudioFormat('DTS-HD MA', isLossless: true);
    }
    if (_hasWord(details, r'dts[-_ ]?hd')) return const AudioFormat('DTS-HD');
    return const AudioFormat('DTS');
  }

  final isLossless = c == 'flac' || c == 'alac' || c.startsWith('pcm');
  return AudioFormat(c.toUpperCase(), isLossless: isLossless);
}

