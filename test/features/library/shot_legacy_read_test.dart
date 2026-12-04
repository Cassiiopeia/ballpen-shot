import 'dart:convert';

import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';
import 'shot_test_factory.dart';

/// 파일에 쓰고 읽은 것과 같은 형태로 변환 (JSON 문자열 왕복)
Object? _roundTripJson(Object? json) => jsonDecode(jsonEncode(json));

void main() {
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

  testRows('옛 저장본·깨진 값 표: 점, 스타일, 샷, 타구 하나 형식', <String, void Function()>{
    '숫자가 아닌 값·빠진 값은 null, 화면 밖 좌표는 그대로, 한계 밖은 null (#84)': () {
      expect(TrajectoryPoint.fromJson('point'), isNull);
      expect(TrajectoryPoint.fromJson(<String, Object?>{'x': 0.1}), isNull);
      expect(
        TrajectoryPoint.fromJson(<String, Object?>{
          'timeMicroseconds': 'soon',
          'x': 0.1,
          'y': 0.2,
        }),
        isNull,
      );
      expect(
        TrajectoryPoint.fromJson(<String, Object?>{
          'timeMicroseconds': 10,
          'x': -3,
          'y': 7.5,
        })!.position,
        const Offset(-3, 7.5),
      );
      expect(
        TrajectoryPoint.fromJson(<String, Object?>{
          'timeMicroseconds': 10,
          'x': 0.5,
          'y': 1e9,
        }),
        isNull,
      );
    },
    '옛 저장본(0..1 값)과 화면 밖 값 저장본을 같은 방식으로 읽음': () {
      final Object? oldSaved = _roundTripJson(<String, Object?>{
        'impactTimeMicroseconds': 1000000,
        'points': <Object?>[
          <String, Object?>{'timeMicroseconds': 1000000, 'x': 0.4, 'y': 0.8},
          <String, Object?>{'timeMicroseconds': 1500000, 'x': 0.5, 'y': 0.2},
        ],
      });
      final Object? offscreenSaved = _roundTripJson(<String, Object?>{
        'impactTimeMicroseconds': 1000000,
        'points': <Object?>[
          <String, Object?>{'timeMicroseconds': 1000000, 'x': 0.4, 'y': 0.8},
          <String, Object?>{'timeMicroseconds': 1500000, 'x': 0.5, 'y': -0.6},
          <String, Object?>{'timeMicroseconds': 2500000, 'x': 0.55, 'y': 1.3},
        ],
      });

      final BallFlight oldFlight = BallFlight.fromJson(oldSaved)!;
      final BallFlight offscreenFlight = BallFlight.fromJson(offscreenSaved)!;
      expect(
        oldFlight.points.map((TrajectoryPoint point) => point.position),
        <Offset>[const Offset(0.4, 0.8), const Offset(0.5, 0.2)],
      );
      expect(offscreenFlight.points.length, 3);
      expect(offscreenFlight.points[1].position.dy, -0.6);
      // 저장 > 읽기 왕복에서도 화면 밖 값 유지
      expect(
        BallFlight.fromJson(_roundTripJson(offscreenFlight.toJson())),
        offscreenFlight,
      );
    },
    '지면 페이드·가장자리 키가 없는 옛 저장본: 지면 페이드 켬, 가장자리 끔': () {
      final Map<String, Object?> legacyJson =
          TrajectoryStyle.fallback
              .copyWith(isGroundFadeEnabled: false, hasEdge: true)
              .toJson()
            ..remove('isGroundFadeEnabled')
            ..remove('hasEdge');
      final TrajectoryStyle style = TrajectoryStyle.fromJson(legacyJson);
      expect(style.isGroundFadeEnabled, isTrue);
      expect(style.hasEdge, isFalse);
    },
    '모르는 enum 이름·형이 다른 값·빠진 값은 기본값': () {
      final TrajectoryStyle style = TrajectoryStyle.fromJson(<String, Object?>{
        'color': 'red',
        'thickness': 900,
        'texture': 'crayon',
        'tail': 7,
        'glowLevel': 'strong',
        'isFadeOutEnabled': 'yes',
      });
      expect(style.color, TrajectoryStyle.fallback.color);
      expect(style.thickness, TrajectoryStyle.maximumThickness);
      expect(style.texture, TrajectoryTexture.solid);
      expect(style.tail, TrajectoryTail.full);
      expect(style.lineEnd, TrajectoryLineEnd.round);
      expect(style.glowLevel, TrajectoryEffectLevel.strong);
      expect(style.isFadeOutEnabled, isFalse);
      expect(TrajectoryStyle.fromJson(null), TrajectoryStyle.fallback);
      expect(TrajectoryStyle.fromJson(<Object?>[]), TrajectoryStyle.fallback);
    },
    '필수값이 없으면 null, 나머지가 빠지면 기본값': () {
      expect(Shot.fromJson(null), isNull);
      expect(Shot.fromJson(<String, Object?>{'id': 'only_id'}), isNull);
      expect(
        Shot.fromJson(<String, Object?>{'id': '', 'videoPath': 'shots/a.mp4'}),
        isNull,
      );

      final Shot shot = Shot.fromJson(<String, Object?>{
        'id': 'bare',
        'videoPath': 'shots/bare.mp4',
        'points': <Object?>[
          'broken',
          <String, Object?>{'timeMicroseconds': 500, 'x': 0.5, 'y': 0.5},
          <String, Object?>{'timeMicroseconds': 100, 'x': 0.1, 'y': 0.1},
        ],
        'createdAt': 'not a date',
      })!;
      expect(shot.thumbnailRelativePath, isNull);
      expect(shot.videoAspectRatio, Shot.defaultVideoAspectRatio);
      expect(shot.isFavorite, isFalse);
      expect(shot.content.style, TrajectoryStyle.fallback);
      expect(shot.content.isMirrored, isFalse);
      // 읽을 수 있는 점만, 시간순
      expect(
        shot.content.points.map((TrajectoryPoint point) => point.time),
        const <Duration>[
          Duration(microseconds: 100),
          Duration(microseconds: 500),
        ],
      );
    },
    '이전 형식(points만 있음)은 타구 하나로 읽음': () {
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
    },
    '이전 형식에 점이 없으면 타구 없음': () {
      final ShotContent legacy = ShotContent.fromJson(<Object?, Object?>{
        'points': <Object?>[],
      });
      expect(legacy.flights, isEmpty);
      expect(legacy.points, isEmpty);
    },
    '읽을 수 없는 타구와 빈 타구는 건너뜀': () {
      final ShotContent content = ShotContent.fromJson(<Object?, Object?>{
        'flights': <Object?>[
          42,
          <String, Object?>{'points': <Object?>[]},
          createFlight(3).toJson(),
        ],
      });
      expect(content.flights, hasLength(1));
      expect(content.flights.single.impactTime, const Duration(seconds: 3));
    },
    '읽을 수 없는 분석 기록은 분석 기록 없음, 잘못된 값은 기본값': () {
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
    },
    '직접 고친 선 기록이 없는 이전 저장분: 분석 뒤 고쳤거나 분석 기록 없이 궤적이 있으면 고친 선으로 읽음': () {
      final DateTime completedAt = DateTime(2026, 12, 2, 10);
      Shot readLegacy({
        required bool hasFlights,
        ShotAnalysis? analysis,
        required DateTime updatedAt,
      }) {
        final Map<String, Object?> json =
            createTestShot(
                id: 'legacy',
                createdAt: completedAt,
                content: hasFlights
                    ? null
                    : createTestShotContent(points: const <TrajectoryPoint>[]),
                analysis: analysis,
              ).copyWith(updatedAt: updatedAt).toJson()
              ..remove('hasUserEditedFlights');
        return Shot.fromJson(_roundTripJson(json))!;
      }

      final ShotAnalysis finished = ShotAnalysis(
        status: ShotAnalysisStatus.finished,
        completedAt: completedAt,
      );
      expect(
        readLegacy(
          hasFlights: true,
          analysis: finished,
          updatedAt: completedAt,
        ).hasUserEditedFlights,
        isFalse,
      );
      expect(
        readLegacy(
          hasFlights: true,
          analysis: finished,
          updatedAt: completedAt.add(const Duration(minutes: 1)),
        ).hasUserEditedFlights,
        isTrue,
      );
      expect(
        readLegacy(
          hasFlights: true,
          updatedAt: completedAt,
        ).hasUserEditedFlights,
        isTrue,
      );
      expect(
        readLegacy(
          hasFlights: false,
          updatedAt: completedAt,
        ).hasUserEditedFlights,
        isFalse,
      );
      // 새 형식은 저장값 그대로, 교체 요청은 이전 저장분이면 false
      final Shot saved = createTestShot(
        id: 'new',
        createdAt: completedAt,
      ).copyWith(hasUserEditedFlights: true);
      expect(
        Shot.fromJson(_roundTripJson(saved.toJson()))!.hasUserEditedFlights,
        isTrue,
      );
      expect(
        ShotAnalysis.fromJson(<String, Object?>{
          'status': 'pending',
        })!.shouldReplaceFlights,
        isFalse,
      );
    },
  });
}
