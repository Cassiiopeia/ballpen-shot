import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/presentation/design/components/bs_glass_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pressable.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 임팩트 후보 패널: 후보 장면(그림 + 시각) 최대 3개 > 고르면 적용, 직접 찍기로 닫음
class ImpactCandidatePanel extends StatelessWidget {
  const ImpactCandidatePanel({
    super.key,
    required this.candidates,
    required this.onCandidatePressed,
    required this.onManualPressed,
  });

  final List<AutoTrackCandidate> candidates;
  final ValueChanged<AutoTrackCandidate> onCandidatePressed;
  final VoidCallback onManualPressed;

  static const String _manualLabel = '직접 찍기';
  static const String _candidateSemanticPrefix = '임팩트 후보';
  // 후보 장면 그림 크기 (논리 픽셀, 세로 영상 비율)
  static const double _previewWidth = 48;
  static const double _previewHeight = 64;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: BsGlassPanel(
        radius: BsRadius.lg,
        padding: const EdgeInsets.all(BsSpacing.sm),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final AutoTrackCandidate candidate in candidates) ...<Widget>[
              _buildCandidate(candidate),
              const SizedBox(width: BsSpacing.sm),
            ],
            BsPillButton(
              label: _manualLabel,
              isCompact: true,
              onPressed: onManualPressed,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCandidate(AutoTrackCandidate candidate) {
    final String timeLabel = _toTimeLabel(candidate.impactTime);
    final Uint8List? previewImage = candidate.previewImage;
    return BsPressable(
      semanticLabel: '$_candidateSemanticPrefix $timeLabel',
      onPressed: () => onCandidatePressed(candidate),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ClipRRect(
            borderRadius: BorderRadius.circular(BsRadius.sm),
            child: Container(
              width: _previewWidth,
              height: _previewHeight,
              color: BsColors.tileFill,
              child: previewImage == null
                  ? const Icon(
                      Icons.sports_golf_rounded,
                      size: BsSizes.icon,
                      color: BsColors.textSecondary,
                    )
                  : Image.memory(
                      previewImage,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    ),
            ),
          ),
          const SizedBox(height: BsSpacing.xs),
          Text(timeLabel, maxLines: 1, style: BsTypography.caption),
        ],
      ),
    );
  }

  /// 영상 시각 > 분:초.백분초 (예: 0:02.13)
  static String _toTimeLabel(Duration time) {
    final int minutes = time.inMinutes;
    final String seconds = (time.inSeconds % Duration.secondsPerMinute)
        .toString()
        .padLeft(2, '0');
    final String centiseconds =
        ((time.inMilliseconds % Duration.millisecondsPerSecond) ~/ 10)
            .toString()
            .padLeft(2, '0');
    return '$minutes:$seconds.$centiseconds';
  }
}
