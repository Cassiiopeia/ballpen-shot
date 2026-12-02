import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/logging/diagnostic_summary_log.dart';
import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_recorder.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';

void main() {
  setUp(DiagnosticSummaryLog.clearForTest);

  test('분석 요약: 파일 이름·영상 메타·후보 점수·강등 사유·구간 읽기 이상을 담음', () {
    final AnalysisDiagnosticsRecorder recorder = AnalysisDiagnosticsRecorder(
      videoFileName: LogValueSanitizer.fileNameOf('/private/var/내 스윙.mp4'),
    );
    recorder.recordVideoInfo(
      const SwingVideoInfo(
        framesPerSecond: 30,
        durationSeconds: 10,
        analysisWidth: 640,
        analysisHeight: 360,
      ),
    );
    recorder.recordSound(hasAudio: true, transientCount: 4);
    recorder.recordRangeReadProblem(
      firstFrameIndex: 10,
      lastFrameIndex: 20,
      requestedCount: 11,
      readCount: 9,
    );
    recorder.recordCandidate(
      const ImpactCandidate(
        timeSeconds: 3.5,
        confidence: 0.8,
        kind: ImpactCandidateKind.ballLaunch,
        hasAudio: true,
        clickScore: 0.2,
      ),
      'demoted to possible (click below minimum)',
    );
    recorder.finishWithoutResult('failed', error: 'timed out');

    final String summary = DiagnosticSummaryLog.recentSummaries().single;
    expect(summary, contains('analysis 내 스윙.mp4'));
    expect(summary, isNot(contains('/private')));
    expect(summary, contains('analysisSize=640x360'));
    expect(summary, contains('sound : transients=4'));
    expect(summary, contains('requested=11 read=9'));
    expect(summary, contains('click=0.20'));
    expect(summary, contains('demoted to possible'));
    expect(summary, contains('result : failed : timed out'));
  });

  test('요약은 한 번만 기록하고 최근 N건만 보관', () {
    final AnalysisDiagnosticsRecorder recorder = AnalysisDiagnosticsRecorder(
      videoFileName: 'a.mp4',
    );
    recorder.finishWithoutResult('cancelled');
    recorder.finishWithoutResult('failed');
    expect(DiagnosticSummaryLog.recentSummaries(), hasLength(1));
    for (int index = 0; index < DiagnosticSummaryLog.capacity + 3; index++) {
      AnalysisDiagnosticsRecorder(
        videoFileName: 'v$index.mp4',
      ).finishWithoutResult('cancelled');
    }
    expect(
      DiagnosticSummaryLog.recentSummaries(),
      hasLength(DiagnosticSummaryLog.capacity),
    );
    expect(
      DiagnosticSummaryLog.recentSummaries(maximumCount: 2).last,
      contains('v12.mp4'),
    );
  });
}
