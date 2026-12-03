import 'dart:convert';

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
