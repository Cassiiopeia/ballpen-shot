import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';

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
  });
}
