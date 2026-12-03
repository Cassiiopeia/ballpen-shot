import 'dart:convert';

import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shot_test_factory.dart';

/// 파일에 쓰고 읽은 것과 같은 형태로 변환 (JSON 문자열 왕복)
Object? _roundTripJson(Object? json) => jsonDecode(jsonEncode(json));

void main() {
  group('TrajectoryPoint', () {
    test('왕복하면 같은 점', () {
      const TrajectoryPoint point = TrajectoryPoint(
        time: Duration(microseconds: 1234567),
        position: Offset(0.25, 0.75),
      );
      expect(TrajectoryPoint.fromJson(_roundTripJson(point.toJson())), point);
    });

    test('숫자가 아닌 값·빠진 값은 null, 화면 밖 좌표는 그대로, 한계 밖은 null (#84)', () {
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
    });

    test('옛 저장본(0..1 값)과 화면 밖 값 저장본을 같은 방식으로 읽음', () {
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
    });
  });

  group('TrajectoryStyle', () {
    test('프리셋 모두 왕복하면 같은 스타일', () {
      for (final TrajectoryPreset preset in trajectoryPresets) {
        expect(
          TrajectoryStyle.fromJson(_roundTripJson(preset.style.toJson())),
          preset.style,
          reason: preset.id,
        );
      }
    });

    test('단색 스타일은 왕복해도 그라데이션 끝 색이 null', () {
      final TrajectoryStyle style = TrajectoryStyle.fromJson(
        _roundTripJson(TrajectoryStyle.fallback.toJson()),
      );
      expect(style.gradientEndColor, isNull);
      expect(style, TrajectoryStyle.fallback);
    });

    test('지면 페이드·가장자리 키가 없는 옛 저장본: 지면 페이드 켬, 가장자리 끔', () {
      final Map<String, Object?> legacyJson =
          TrajectoryStyle.fallback
              .copyWith(isGroundFadeEnabled: false, hasEdge: true)
              .toJson()
            ..remove('isGroundFadeEnabled')
            ..remove('hasEdge');
      final TrajectoryStyle style = TrajectoryStyle.fromJson(legacyJson);
      expect(style.isGroundFadeEnabled, isTrue);
      expect(style.hasEdge, isFalse);
    });

    test('모르는 enum 이름·형이 다른 값·빠진 값은 기본값', () {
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
    });
  });

  group('Shot', () {
    test('왕복하면 모든 값이 같음', () {
      final Shot shot = Shot(
        id: 'shot_1',
        videoRelativePath: 'shots/shot_1.mov',
        thumbnailRelativePath: 'shots/shot_1.jpg',
        videoAspectRatio: 16 / 9,
        content: createTestShotContent(
          style: trajectoryPresets[2].style,
          isMirrored: true,
        ),
        isFavorite: true,
        createdAt: DateTime(2026, 12, 2, 10, 30),
        updatedAt: DateTime(2026, 12, 3, 8),
      );
      final Shot restored = Shot.fromJson(_roundTripJson(shot.toJson()))!;

      expect(restored.id, shot.id);
      expect(restored.videoRelativePath, shot.videoRelativePath);
      expect(restored.thumbnailRelativePath, shot.thumbnailRelativePath);
      expect(restored.videoAspectRatio, shot.videoAspectRatio);
      expect(restored.content.points, shot.content.points);
      expect(restored.content.style, shot.content.style);
      expect(restored.content.selectedPresetId, isNull);
      expect(restored.content.isMirrored, isTrue);
      expect(restored.isFavorite, isTrue);
      expect(restored.createdAt, shot.createdAt);
      expect(restored.updatedAt, shot.updatedAt);
    });

    test('점 0개 샷도 왕복', () {
      final Shot shot = createTestShot(
        id: 'empty',
        createdAt: DateTime(2026, 12, 2),
        content: createTestShotContent(points: const <TrajectoryPoint>[]),
      );
      expect(
        Shot.fromJson(_roundTripJson(shot.toJson()))!.content.points,
        isEmpty,
      );
    });

    test('필수값이 없으면 null, 나머지가 빠지면 기본값', () {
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
    });
  });

  group('ShotLibraryIndex', () {
    test('스키마 버전을 기록하고 샷·기본 스타일이 왕복', () {
      final ShotLibraryIndex index = ShotLibraryIndex(
        shots: <Shot>[
          createTestShot(id: 'first', createdAt: DateTime(2026, 12, 1)),
          createTestShot(id: 'second', createdAt: DateTime(2026, 12, 2)),
        ],
        defaultStyle: trajectoryPresets[4].style,
      );
      final Object? json = _roundTripJson(index.toJson());
      expect(
        (json! as Map<String, Object?>)[ShotLibraryIndex.schemaVersionKey],
        ShotLibraryIndex.currentSchemaVersion,
      );

      final ShotLibraryIndex restored = ShotLibraryIndex.fromJson(json);
      expect(restored.shots.map((Shot shot) => shot.id), <String>[
        'first',
        'second',
      ]);
      expect(restored.defaultStyle, trajectoryPresets[4].style);
    });

    test('깨진 샷은 건너뛰고, 더 높은 스키마 버전·모르는 키도 읽음', () {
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
    });

    test('최상위가 객체가 아니면 FormatException', () {
      expect(
        () => ShotLibraryIndex.fromJson(<Object?>[]),
        throwsFormatException,
      );
    });
  });

  test('ShotContent.hasSameEditAs: 점·스타일·좌우 반전만 비교', () {
    final ShotContent content = createTestShotContent();
    expect(
      content.hasSameEditAs(
        ShotContent(points: List.of(content.points), style: content.style),
      ),
      isTrue,
    );
    expect(
      content.hasSameEditAs(createTestShotContent(isMirrored: true)),
      isFalse,
    );
    expect(
      content.hasSameEditAs(
        createTestShotContent(points: const <TrajectoryPoint>[]),
      ),
      isFalse,
    );
  });
}
