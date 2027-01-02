import 'package:flutter/material.dart';

import 'audio_inspector_controller.dart';
import 'media_inspector_controller.dart';

class LeftMediaBadges extends StatelessWidget {
  final AudioInspectorController audioInspector;
  final MediaInspectorController mediaInspector;

  const LeftMediaBadges({
    super.key,
    required this.audioInspector,
    required this.mediaInspector,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<VideoBadgeInfo>(
          valueListenable: mediaInspector.videoBadge,
          builder: (_, vInfo, __) {
            if (vInfo.hdrLabel == null && vInfo.resolution == null) {
              return const SizedBox.shrink();
            }

            final borderColor = vInfo.isDolbyVision
                ? const Color(0xFFE11D48)
                : vInfo.isHdr
                ? Colors.amberAccent
                : Colors.white24;

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.78),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: borderColor.withOpacity(0.85)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    vInfo.isHdr ? Icons.hd : Icons.tv,
                    size: 16,
                    color: vInfo.isDolbyVision
                        ? const Color(0xFFFB7185)
                        : vInfo.isHdr
                        ? Colors.amberAccent
                        : Colors.white70,
                  ),
                  const SizedBox(width: 6),
                  if (vInfo.hdrLabel != null)
                    Text(
                      vInfo.hdrLabel!,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: Colors.white,
                      ),
                    ),
                  if (vInfo.resolution != null) ...[
                    const SizedBox(width: 6),
                    _BadgePill(vInfo.resolution!),
                  ],
                  if (vInfo.codec != null) ...[
                    const SizedBox(width: 4),
                    _BadgePill(vInfo.codec!),
                  ],
                  if (vInfo.fps != null) ...[
                    const SizedBox(width: 4),
                    _BadgePill(vInfo.fps!),
                  ],
                ],
              ),
            );
          },
        ),
        ValueListenableBuilder<AudioBadgeInfo>(
          valueListenable: audioInspector.badge,
          builder: (_, aInfo, __) {
            if (aInfo.label == AudioBadgeInfo.empty.label) {
              return const SizedBox.shrink();
            }

            final accent = aInfo.isSpatial
                ? Colors.amberAccent
                : aInfo.isLossless
                ? Colors.cyanAccent
                : Colors.white70;

            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.78),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: accent.withOpacity(0.75)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    aInfo.isSpatial ? Icons.surround_sound : Icons.graphic_eq,
                    size: 16,
                    color: accent,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    aInfo.label,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                      color: Colors.white,
                    ),
                  ),
                  if (aInfo.channels != null) ...[
                    const SizedBox(width: 6),
                    _BadgePill(aInfo.channels!),
                  ],
                  if (aInfo.sampleRate != null) ...[
                    const SizedBox(width: 4),
                    _BadgePill(aInfo.sampleRate!),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _BadgePill extends StatelessWidget {
  final String text;
  const _BadgePill(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: Colors.white12,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10, color: Colors.white70),
      ),
    );
  }
}

