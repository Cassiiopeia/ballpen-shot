import 'dart:convert';

import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shot_test_factory.dart';

/// 파일에 쓰고 읽은 것과 같은 형태로 변환 (JSON 문자열 왕복)
Object? _roundTripJson(Object? json) => jsonDecode(jsonEncode(json));

void main() {
  group('타구 여러 개 (스키마 2)', () {
    BallFlight createFlight(int impactSeconds) => BallFlight(
      impactTime: Duration(seconds: impactSeconds),
      points: <TrajectoryPoint>[
        TrajectoryPoint(
          time: Duration(seconds: impactSeconds),
          position: const Offset(0.5, 0.8),
        ),
        TrajectoryPoint(
          time: Duration(seconds: impactSeconds + 1),
          position: const Offset(0.5, 0.4),
        ),
      ],
    );

    test('타구 여러 개를 왕복하면 같은 내용', () {
      final ShotContent content = ShotContent(
        flights: <BallFlight>[createFlight(2), createFlight(7)],
        style: trajectoryPresets.first.style,
      );
      final ShotContent restored = ShotContent.fromJson(
        _roundTripJson(content.toJson())! as Map<Object?, Object?>,
      );
      expect(restored.flights, hasLength(2));
      expect(restored.hasSameEditAs(content), isTrue);
      expect(restored.flights[1].impactTime, const Duration(seconds: 7));
    });

    test('이전 형식(points만 있음)은 타구 하나로 읽음', () {
      final ShotContent legacy = ShotContent.fromJson(<Object?, Object?>{
        'points': <Object?>[
          for (final TrajectoryPoint point in testTrajectoryPoints)
            point.toJson(),
        ],
        'style': trajectoryPresets.first.style.toJson(),
      });
      expect(legacy.flights, hasLength(1));
      expect(legacy.flights.single.points, testTrajectoryPoints);
      expect(legacy.flights.single.impactTime, isNull);
      expect(legacy.points, testTrajectoryPoints);
    });

    test('이전 형식에 점이 없으면 타구 없음', () {
      final ShotContent legacy = ShotContent.fromJson(<Object?, Object?>{
        'points': <Object?>[],
      });
      expect(legacy.flights, isEmpty);
      expect(legacy.points, isEmpty);
    });

    test('새 형식은 첫 타구의 점을 points에도 남기고 색인 버전은 2', () {
      final ShotContent content = ShotContent(
        flights: <BallFlight>[createFlight(2), createFlight(7)],
        style: trajectoryPresets.first.style,
      );
      final Map<String, Object?> json = content.toJson();
      expect((json['points']! as List<Object?>), hasLength(2));
      expect((json['flights']! as List<Object?>), hasLength(2));
      expect(ShotLibraryIndex.currentSchemaVersion, 2);
    });

    test('버전 1 색인 파일의 샷을 읽으면 궤적이 타구 하나로 들어옴', () {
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
    });

    test('읽을 수 없는 타구와 빈 타구는 건너뜀', () {
      final ShotContent content = ShotContent.fromJson(<Object?, Object?>{
        'flights': <Object?>[
          42,
          <String, Object?>{'points': <Object?>[]},
          createFlight(3).toJson(),
        ],
      });
      expect(content.flights, hasLength(1));
      expect(content.flights.single.impactTime, const Duration(seconds: 3));
    });
  });
}
