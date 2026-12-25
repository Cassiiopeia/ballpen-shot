import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';

import '../library/shot_test_factory.dart';

void main() {
  test('analysis range survives save, retry and old records read as whole', () {
    const AnalysisRange range = AnalysisRange(
      start: Duration(seconds: 40),
      end: Duration(seconds: 62),
    );
    final ShotAnalysis requested = ShotAnalysis(
      status: ShotAnalysisStatus.pending,
      analysisRange: range,
    );

    final ShotAnalysis restored = ShotAnalysis.fromJson(
      requested.withAttemptStarted().withAttemptInterrupted().toJson(),
    )!;

    expect(restored.analysisRange, range);
    expect(
      ShotAnalysis.fromJson(ShotAnalysis.requested.toJson())!.analysisRange,
      isNull,
    );

    // 분석 취소 > 저장·읽기 > 다시 분석: 같은 구간, 값이 없는 저장분은 전체
    Shot reload(Shot shot) => Shot.fromJson(shot.toJson())!;
    final Shot shot = createTestShot(
      id: 'ranged',
      createdAt: DateTime(2026, 12, 25),
      analysis: requested,
    );
    final Shot cancelled = reload(shot.withAnalysisCleared());
    expect(cancelled.analysis, isNull);
    expect(cancelled.withAnalysisRequested().analysis!.analysisRange, range);
    // 구간 A 취소 > 앱 재시작 > 다시 분석: 이어받은 뒤에는 따로 남기지 않음
    final Shot requestedAgain = reload(cancelled.withAnalysisRequested());
    expect(requestedAgain.analysis!.analysisRange, range);
    expect(requestedAgain.clearedAnalysisRange, isNull);
    // 구간 A 취소 > 전체 분석 > 취소 > 다시 분석: 옛 구간이 살아나지 않음
    final Shot wholeCancelled = cancelled
        .copyWith(analysis: () => ShotAnalysis.requested)
        .withAnalysisCleared();
    expect(
      reload(wholeCancelled).withAnalysisRequested().analysis!.analysisRange,
      isNull,
    );
    expect(
      reload(
        createTestShot(id: 'whole', createdAt: DateTime(2026, 12, 25)),
      ).withAnalysisRequested().analysis!.analysisRange,
      isNull,
    );
  });
}
