import 'dart:convert';

import 'package:ballpen_shot/core/logging/diagnostic_summary_log.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_judgement_formatter.dart';
import 'package:ballpen_shot/features/auto_track/domain/analysis_judgement.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/trajectory_sanity_report.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'shot_test_factory.dart';

/// 파일에 쓰고 읽은 것과 같은 형태로 변환 (JSON 문자열 왕복)
Object? _roundTripJson(Object? json) => jsonDecode(jsonEncode(json));

void main() {
  final DateTime createdAt = DateTime(2026, 12, 2, 10);
  final DateTime completedAt = DateTime(2026, 12, 2, 10, 5);
  final BallFlight flight = BallFlight(
    points: testTrajectoryPoints,
    impactTime: const Duration(seconds: 2),
  );

  testRows('색인 승계 표: 버전 1·2 > 3, 상위 버전, 깨진 항목', <String, void Function()>{
    '새 영상의 착지 후 페이드만 저장하고 이전 기본값은 꺼짐': () {
      final original = trajectoryPresets.first.style;
      expect(original.isFadeOutEnabled, isFalse);
      final saved = const ShotLibraryIndex().withDefaultStyle(
        original.copyWith(isFadeOutEnabled: true),
      );
      final restored = ShotLibraryIndex.fromJson(
        _roundTripJson(saved.toJson()),
      );
      expect(restored.defaultStyle?.isFadeOutEnabled, isTrue);
      expect(
        restored.defaultStyle?.copyWith(isFadeOutEnabled: false),
        original,
      );
    },
    '색인 버전은 3': () {
      expect(ShotLibraryIndex.currentSchemaVersion, 3);
      expect(
        const ShotLibraryIndex().toJson()[ShotLibraryIndex.schemaVersionKey],
        3,
      );
    },
    '버전 1 색인 파일의 샷을 읽으면 궤적이 타구 하나로 들어옴': () {
      final ShotLibraryIndex index = ShotLibraryIndex.fromJson(
        _roundTripJson(<String, Object?>{
          'schemaVersion': 1,
          'shots': <Object?>[
            <String, Object?>{
              'id': 'old',
              'videoPath': 'shots/old.mp4',
              'points': <Object?>[
                for (final TrajectoryPoint point in testTrajectoryPoints)
                  point.toJson(),
              ],
              'style': trajectoryPresets.first.style.toJson(),
            },
          ],
        }),
      );
      expect(index.shots.single.content.flights, hasLength(1));
      expect(index.shots.single.content.points, testTrajectoryPoints);
    },
    '버전 2 색인(analysis 없음)의 샷은 분석 기록 없음으로 읽고 궤적은 그대로': () {
      final ShotLibraryIndex index = ShotLibraryIndex.fromJson(
        _roundTripJson(<String, Object?>{
          'schemaVersion': 2,
          'shots': <Object?>[
            <String, Object?>{
              'id': 'old',
              'videoPath': 'shots/old.mp4',
              'flights': <Object?>[flight.toJson()],
              'points': <Object?>[
                for (final TrajectoryPoint point in testTrajectoryPoints)
                  point.toJson(),
              ],
              'style': trajectoryPresets.first.style.toJson(),
              'isFavorite': true,
              'createdAt': createdAt.toIso8601String(),
            },
          ],
        }),
      );
      final Shot shot = index.shots.single;
      expect(shot.analysis, isNull);
      expect(shot.content.flights, <BallFlight>[flight]);
      expect(shot.isFavorite, isTrue);

      // 버전 3으로 다시 써도 분석 기록 없음 유지
      final Shot rewritten = ShotLibraryIndex.fromJson(
        _roundTripJson(index.toJson()),
      ).shots.single;
      expect(rewritten.analysis, isNull);
      expect(rewritten.content.flights, <BallFlight>[flight]);
    },
    '깨진 샷은 건너뛰고, 더 높은 스키마 버전·모르는 키도 읽음': () {
      final ShotLibraryIndex index = ShotLibraryIndex.fromJson(
        <String, Object?>{
          'schemaVersion': 99,
          'futureFeature': true,
          'shots': <Object?>[
            42,
            <String, Object?>{'id': 'kept', 'videoPath': 'shots/kept.mp4'},
            <String, Object?>{'videoPath': 'shots/no_id.mp4'},
          ],
        },
      );
      expect(index.shots.single.id, 'kept');
      expect(index.defaultStyle, isNull);
    },
    '최상위가 객체가 아니면 FormatException': () {
      expect(
        () => ShotLibraryIndex.fromJson(<Object?>[]),
        throwsFormatException,
      );
    },
    '분석 판단값(#69): 왕복 그대로, 옛 판·깨진 후보 견딤, 방향 따로, 긴 이상에도 판정 줄 유지': () {
      final String longIssue = 'speed jump ${'x' * 320}';
      final AnalysisCandidateJudgement
      candidate = AnalysisCandidateJudgement.fromCandidate(
        ImpactCandidate(
          timeSeconds: 3.5,
          confidence: 0.82,
          kind: ImpactCandidateKind.ballLaunch,
          trajectorySanity: TrajectorySanityReport(
            points: const <TimedScreenPoint>[],
            correctedPointCount: 2,
            issueDescriptions: <String>[
              'horizontal ${TrajectorySanityReport.directionReversedMarker} 2 times',
              longIssue,
            ],
            correctionNotes: const <String>[],
            demotionReason: 'lateral deviation',
          ),
        ),
        decision: 'demoted to possible (trajectory sanity)',
        framesPerSecond: 30,
      );
      final AnalysisJudgement judgement = AnalysisJudgement(
        videoFileName: 'shot_1.mp4',
        recordedAt: createdAt,
        outcome: AnalysisJudgementOutcome.success,
        contextLines: const <String>['sound : transients=2'],
        candidates: <AnalysisCandidateJudgement>[candidate],
        stageMilliseconds: const <String, int>{'total': 1200},
        confirmedShotCount: 0,
        possibleShotCount: 1,
      );
      final AnalysisJudgement rewritten = AnalysisJudgement.fromJson(
        _roundTripJson(judgement.toJson()),
      )!;
      expect(rewritten.toJson(), judgement.toJson());
      expect(rewritten.candidates.single.frameIndex, 105);
      expect(rewritten.candidates.single.directionIssues, <String>[
        'horizontal direction reversed 2 times',
      ]);
      expect(rewritten.soundLine, 'sound : transients=2');

      // 옛 판·모르는 값: 후보 필드가 빠지면 기본값, 시각 없는 후보는 버림, 끝 상태를 모르면 판단값 없음
      final AnalysisJudgement? legacy = AnalysisJudgement.fromJson(
        <String, Object?>{
          'judgedAt': createdAt.toIso8601String(),
          'outcome': 'failed',
          'candidates': <Object?>[
            <String, Object?>{'timeSeconds': 1, 'sanityStatus': 'future'},
            <String, Object?>{'kind': 'ballLaunch'},
          ],
        },
      );
      expect(legacy!.candidates.single.decision, 'unknown');
      expect(
        legacy.candidates.single.sanityStatus,
        CandidateSanityStatus.notChecked,
      );
      expect(
        AnalysisJudgement.fromJson(<String, Object?>{'outcome': 'paused'}),
        isNull,
      );

      // 요약 줄 300자 제한: 이상 줄만 잘리고 판정 줄은 그대로
      DiagnosticSummaryLog.clearForTest();
      DiagnosticSummaryLog.record(
        AnalysisJudgementFormatter.toSummaryLines(judgement),
      );
      expect(
        DiagnosticSummaryLog.recentSummaries().single.split('\n'),
        contains('  decision : demoted to possible (trajectory sanity)'),
      );
    },
  });

  final Shot emptyShot = createTestShot(
    id: 'empty',
    createdAt: createdAt,
    content: createTestShotContent(points: const <TrajectoryPoint>[]),
    analysis: const ShotAnalysis(
      status: ShotAnalysisStatus.pending,
      attemptCount: 1,
    ),
  );

  testRows(
    '분석 병합 규칙 표: 빈 샷은 적용, 편집한 샷은 적용 대기, 실패는 궤적 유지',
    <String, void Function()>{
      '저장된 궤적이 없으면 확인된 타구가 궤적이 되고 스타일은 그대로': () {
        final Shot finished = emptyShot.withAnalysisFinished(
          confirmedFlights: <BallFlight>[flight],
          possibleShotCount: 2,
          now: completedAt,
        );
        expect(finished.content.flights, <BallFlight>[flight]);
        expect(finished.content.style, emptyShot.content.style);
        expect(finished.analysis!.status, ShotAnalysisStatus.finished);
        expect(finished.analysis!.attemptCount, 1);
        expect(finished.analysis!.confirmedShotCount, 1);
        expect(finished.analysis!.possibleShotCount, 2);
        expect(finished.analysis!.completedAt, completedAt);
        expect(finished.analysis!.pendingFlights, isEmpty);
      },
      '저장된 궤적이 있으면 덮어쓰지 않고 적용 대기로 보관, 편집 저장이 적용 대기를 비움': () {
        final Shot editedShot = emptyShot.withUserEdit(
          createTestShotContent(),
          createdAt,
        );
        expect(editedShot.analysis!.status, ShotAnalysisStatus.pending);

        final Shot finished = editedShot.withAnalysisFinished(
          confirmedFlights: <BallFlight>[flight],
          possibleShotCount: 0,
          now: completedAt,
        );
        expect(finished.content.points, testTrajectoryPoints);
        expect(finished.content.flights, hasLength(1));
        expect(finished.content.flights.single.impactTime, isNull);
        expect(finished.analysis!.pendingFlights, <BallFlight>[flight]);
        expect(finished.updatedAt, createdAt);

        final Shot savedAgain = finished.withUserEdit(
          createTestShotContent(),
          completedAt,
        );
        expect(savedAgain.analysis!.pendingFlights, isEmpty);
        expect(savedAgain.analysis!.confirmedShotCount, 1);
      },
      '실패는 사유를 남기고 궤적을 건드리지 않음': () {
        final Shot failed = emptyShot.withAnalysisFailed(
          failureReasonName: 'incompleteOperation',
          now: completedAt,
        );
        expect(failed.content.flights, isEmpty);
        expect(failed.analysis!.status, ShotAnalysisStatus.failed);
        expect(failed.analysis!.failureReasonName, 'incompleteOperation');
      },
    },
  );
}
