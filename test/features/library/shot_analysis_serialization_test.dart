import 'dart:convert';

import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shot_test_factory.dart';

Object? _roundTripJson(Object? json) => jsonDecode(jsonEncode(json));

void main() {
  final DateTime createdAt = DateTime(2026, 12, 2, 10);
  final DateTime completedAt = DateTime(2026, 12, 2, 10, 5);
  final BallFlight flight = BallFlight(
    points: testTrajectoryPoints,
    impactTime: const Duration(seconds: 2),
  );

  test('색인 버전은 3', () {
    expect(ShotLibraryIndex.currentSchemaVersion, 3);
    expect(
      const ShotLibraryIndex().toJson()[ShotLibraryIndex.schemaVersionKey],
      3,
    );
  });

  test('버전 2 색인(analysis 없음)의 샷은 분석 기록 없음으로 읽고 궤적은 그대로', () {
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
  });

  test('분석 기록 왕복: 상태, 시도 횟수, 타구·후보 수, 끝난 시각, 실패 사유, 적용 대기 타구', () {
    final Shot shot = createTestShot(
      id: 'analyzed',
      createdAt: createdAt,
      analysis: ShotAnalysis(
        status: ShotAnalysisStatus.failed,
        attemptCount: 2,
        confirmedShotCount: 1,
        possibleShotCount: 3,
        completedAt: completedAt,
        failureReasonName: 'timeout',
        pendingFlights: <BallFlight>[flight],
      ),
    );
    final ShotAnalysis analysis = Shot.fromJson(
      _roundTripJson(shot.toJson()),
    )!.analysis!;
    expect(analysis.status, ShotAnalysisStatus.failed);
    expect(analysis.attemptCount, 2);
    expect(analysis.confirmedShotCount, 1);
    expect(analysis.possibleShotCount, 3);
    expect(analysis.completedAt, completedAt);
    expect(analysis.failureReasonName, 'timeout');
    expect(analysis.pendingFlights, <BallFlight>[flight]);
  });

  test('읽을 수 없는 분석 기록은 분석 기록 없음, 잘못된 값은 기본값', () {
    expect(ShotAnalysis.fromJson(42), isNull);
    expect(
      ShotAnalysis.fromJson(<String, Object?>{'status': 'unknownStatus'}),
      isNull,
    );
    final ShotAnalysis analysis = ShotAnalysis.fromJson(<String, Object?>{
      'status': 'pending',
      'attemptCount': -4,
      'confirmedShotCount': 'many',
      'completedAt': 12,
      'pendingFlights': <Object?>[
        7,
        <String, Object?>{'points': <Object?>[]},
      ],
    })!;
    expect(analysis.status, ShotAnalysisStatus.pending);
    expect(analysis.attemptCount, 0);
    expect(analysis.confirmedShotCount, 0);
    expect(analysis.completedAt, isNull);
    expect(analysis.pendingFlights, isEmpty);
  });

  group('저장 병합 규칙', () {
    final Shot emptyShot = createTestShot(
      id: 'empty',
      createdAt: createdAt,
      content: createTestShotContent(points: const <TrajectoryPoint>[]),
      analysis: const ShotAnalysis(
        status: ShotAnalysisStatus.pending,
        attemptCount: 1,
      ),
    );

    test('저장된 궤적이 없으면 확인된 타구가 궤적이 되고 스타일은 그대로', () {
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
    });

    test('저장된 궤적이 있으면 덮어쓰지 않고 적용 대기로 보관, 편집 저장이 적용 대기를 비움', () {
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
    });

    test('실패는 사유를 남기고 궤적을 건드리지 않음', () {
      final Shot failed = emptyShot.withAnalysisFailed(
        failureReasonName: 'incompleteOperation',
        now: completedAt,
      );
      expect(failed.content.flights, isEmpty);
      expect(failed.analysis!.status, ShotAnalysisStatus.failed);
      expect(failed.analysis!.failureReasonName, 'incompleteOperation');
    });
  });
}
