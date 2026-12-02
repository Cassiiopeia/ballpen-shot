import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/logging/diagnostic_summary_log.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_recorder.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_summary_reader.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';

void main() {
  setUp(DiagnosticSummaryLog.clearForTest);

  test('기록기가 남긴 요약을 같은 영상 이름으로 찾아 후보 판단값을 읽음 (형식 원본 일치)', () {
    final AnalysisDiagnosticsRecorder recorder = AnalysisDiagnosticsRecorder(
      videoFileName: '내 스윙.mp4',
    );
    recorder.recordSound(hasAudio: true, transientCount: 4);
    recorder.recordCandidate(
      const ImpactCandidate(
        timeSeconds: 3.5,
        confidence: 0.8,
        kind: ImpactCandidateKind.ballLaunch,
        hasMeaningfulSoundCandidate: true,
        clickScore: 0.2,
      ),
      'demoted to possible (click below minimum)',
    );
    recorder.finishWithoutResult('cancelled');

    final AnalysisDiagnosticsSnapshot snapshot =
        AnalysisDiagnosticsSummaryReader.findLatestFor(
          '/private/var/내 스윙.mp4',
        )!;
    expect(snapshot.soundLine, 'sound : transients=4');
    expect(snapshot.resultLine, 'result : cancelled');
    final AnalysisCandidateDiagnostics candidate = snapshot.candidates.single;
    expect(candidate.timeLabel, '3.50s');
    expect(candidate.kindName, 'ballLaunch');
    expect(candidate.confidenceLabel, '0.80');
    expect(candidate.clickScoreLabel, '0.20');
    expect(candidate.sanityLabel, 'none');
    expect(candidate.decision, 'demoted to possible (click below minimum)');
  });

  test('다른 영상의 요약만 있으면 null, 같은 영상이 여러 번이면 가장 최근 것', () {
    DiagnosticSummaryLog.record(const <String>[
      'analysis a.mp4',
      'result : first',
    ]);
    DiagnosticSummaryLog.record(const <String>[
      'analysis b.mp4',
      'result : other',
    ]);
    DiagnosticSummaryLog.record(const <String>[
      'analysis a.mp4',
      'result : second',
    ]);
    expect(AnalysisDiagnosticsSummaryReader.findLatestFor('/x/c.mp4'), isNull);
    expect(
      AnalysisDiagnosticsSummaryReader.findLatestFor('/x/a.mp4')!.resultLine,
      'result : second',
    );
  });

  test('길이 제한으로 잘린 후보 줄: 판정은 null, 앞쪽 값은 유지', () {
    final AnalysisCandidateDiagnostics
    candidate = AnalysisDiagnosticsSummaryReader.parseCandidateLine(
      't=1.00s kind=ballMoved confidence=0.40 click=0.10 sanity=corrected:2 demotion:launch...',
    );
    expect(candidate.kindName, 'ballMoved');
    expect(candidate.sanityLabel, 'corrected:2 demotion:launch...');
    expect(candidate.decision, isNull);
  });
}
