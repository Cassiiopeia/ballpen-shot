import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/auto_track/presentation/analysis_method_labels.dart';
import 'package:ballpen_shot/features/auto_track/presentation/widgets/analysis_method_picker.dart';
import 'package:ballpen_shot/presentation/design/components/bs_list_row.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';

/// 설정 분석 방식 줄: 제목 줄(기준 영상 길이) + 아래 분석 방식 고르기 (편집 화면 분석 탭과 같은 위젯)
class AnalysisAccuracyModeRow extends StatelessWidget {
  const AnalysisAccuracyModeRow({super.key});

  // 설정 화면 예상 시간 기준 영상 길이 (초, 1분)
  static const double _referenceVideoSeconds = 60;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        BsListRow(
          icon: Icons.speed_rounded,
          title: AnalysisMethodLabels.title,
          valueText: AnalysisMethodLabels.formatReferenceVideo(
            _referenceVideoSeconds,
          ),
        ),
        // 좌우 여백은 줄 안쪽 여백과 맞춤
        const Padding(
          padding: EdgeInsets.only(bottom: BsSpacing.lg),
          child: AnalysisMethodPicker(
            referenceVideoSeconds: _referenceVideoSeconds,
            horizontalPadding: BsSpacing.cardInset,
          ),
        ),
      ],
    );
  }
}
