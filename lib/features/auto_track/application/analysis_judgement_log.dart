import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_judgement.dart';

/// 이 프로세스의 최근 분석 판단값 (구조화 값, 최근 N건): 편집 화면 패널·대기열 저장이 영상별로 찾음
/// 앱을 다시 켜면 비어 있음 > 샷 판단값은 샷 폴더 파일에서 읽음
abstract final class AnalysisJudgementLog {
  // 보관하는 최근 분석 수 (DiagnosticSummaryLog 와 같은 수)
  static const int capacity = 10;

  static final Queue<AnalysisJudgement> _judgements =
      Queue<AnalysisJudgement>();

  /// 한 건 추가 (가득 차면 가장 오래된 것 제거)
  static void record(AnalysisJudgement judgement) {
    _judgements.addLast(judgement);
    while (_judgements.length > capacity) {
      _judgements.removeFirst();
    }
  }

  /// 가장 최근 판단값 (없으면 null)
  static AnalysisJudgement? get latest =>
      _judgements.isEmpty ? null : _judgements.last;

  /// 이 영상의 가장 최근 판단값 (파일 이름으로 찾음, 없으면 null)
  static AnalysisJudgement? findLatestFor(String videoPath) {
    final String videoFileName = LogValueSanitizer.fileNameOf(videoPath);
    for (final AnalysisJudgement judgement in _judgements.toList().reversed) {
      if (judgement.videoFileName == videoFileName) return judgement;
    }
    return null;
  }

  @visibleForTesting
  static void clearForTest() => _judgements.clear();
}
