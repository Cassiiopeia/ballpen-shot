import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/presentation/widgets/editor_trajectory_layer.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_visible_range.dart';
import '../../support/table_test_runner.dart';

// 1초 > 3초 포물선 (왼쪽 아래 > 꼭대기 > 오른쪽 아래)
const List<TrajectoryPoint> _flightPoints = <TrajectoryPoint>[
  TrajectoryPoint(time: Duration(seconds: 1), position: Offset(0.1, 0.9)),
  TrajectoryPoint(time: Duration(seconds: 2), position: Offset(0.5, 0.1)),
  TrajectoryPoint(time: Duration(seconds: 3), position: Offset(0.9, 0.9)),
];

/// 그려진 선의 가로 범위 (불투명 픽셀 기준, 없으면 null)
Future<(double, double)?> _readInkSpan(
  WidgetTester tester,
  GlobalKey boundaryKey,
) async {
  final RenderRepaintBoundary boundary =
      boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final ui.Image image = (await tester.runAsync<ui.Image>(boundary.toImage))!;
  final ByteData bytes = (await tester.runAsync<ByteData?>(
    () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
  ))!;
  int left = image.width;
  int right = -1;
  for (int pixel = 0; pixel < image.width * image.height; pixel++) {
    if (bytes.getUint8(pixel * 4 + 3) < 40) continue;
    final int x = pixel % image.width;
    if (x < left) left = x;
    if (x > right) right = x;
  }
  return right < 0 ? null : (left.toDouble(), right.toDouble());
}

void main() {
  testWidgets(
    '꼬리·페이드: 착지 뒤 따라옴·출발점부터 지움, 재생 시각을 따라 이동, 정지 중 바꾸면 다시 그림 (#167, #170)',
    (WidgetTester tester) async {
      final ValueNotifier<Duration> position = ValueNotifier<Duration>(
        const Duration(milliseconds: 3200),
      );
      final ValueNotifier<bool> isPlaying = ValueNotifier<bool>(false);
      final GlobalKey boundaryKey = GlobalKey();
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      container.listen(editorProvider, (_, _) {});
      final EditorNotifier notifier = container.read(editorProvider.notifier);
      notifier.addFlights(<BallFlight>[
        BallFlight(impactTime: Duration(seconds: 1), points: _flightPoints),
        // 선택하지 않은 타구: 선택하면 멈춘 동안 끝까지 그려 꼬리·페이드가 안 보임 (#389)
      ], shouldSelectAdded: false);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: RepaintBoundary(
                key: boundaryKey,
                child: SizedBox.square(
                  dimension: 200,
                  child: EditorTrajectoryLayer(
                    position: position,
                    isPlaying: isPlaying,
                    videoDuration: const Duration(seconds: 5),
                    isPointDragging: ValueNotifier<bool>(false),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await runRows(<String, FutureOr<void> Function()>{
        '짧은 꼬리는 착지 뒤 착지점으로 따라와 사라짐': () {
          final TrajectoryCurve curve = TrajectoryCurve.fromPoints(
            _flightPoints,
          );
          const TrajectoryStyle shortTail = TrajectoryStyle(
            color: Color(0xffffffff),
            tail: TrajectoryTail.short,
          );
          final landing = TrajectoryVisibleRange.at(
            curve: curve,
            style: shortTail,
            time: const Duration(seconds: 3),
          )!;
          final afterLanding = TrajectoryVisibleRange.at(
            curve: curve,
            style: shortTail,
            time: const Duration(milliseconds: 3200),
          )!;
          expect(landing.end, 1);
          expect(afterLanding.start, greaterThan(landing.start));
          expect(
            TrajectoryVisibleRange.at(
              curve: curve,
              style: shortTail,
              time: const Duration(milliseconds: 3500),
            ),
            isNull,
          );
        },
        '페이드는 유지 뒤 출발점 쪽부터 지우고 끝나면 없음': () {
          final TrajectoryCurve curve = TrajectoryCurve.fromPoints(
            _flightPoints,
          );
          const TrajectoryStyle fading = TrajectoryStyle(
            color: Color(0xffffffff),
            isFadeOutEnabled: true,
          );
          expect(
            TrajectoryVisibleRange.at(
              curve: curve,
              style: fading,
              time: const Duration(milliseconds: 3900),
            )!.start,
            0,
          );
          final erasing = TrajectoryVisibleRange.at(
            curve: curve,
            style: fading,
            time: const Duration(milliseconds: 4400),
          )!;
          expect(erasing.start, inExclusiveRange(0, 1));
          expect(erasing.end, 1);
          expect(
            TrajectoryVisibleRange.at(
              curve: curve,
              style: fading,
              time: const Duration(seconds: 5),
            ),
            isNull,
          );
        },
        '재생 중 짧은 꼬리는 시각마다 앞으로 이동': () async {
          notifier.updateStyle(
            (TrajectoryStyle style) =>
                style.copyWith(tail: TrajectoryTail.short),
          );
          isPlaying.value = true;
          position.value = const Duration(milliseconds: 1600);
          await tester.pump();
          final (double, double)? early = await _readInkSpan(
            tester,
            boundaryKey,
          );
          position.value = const Duration(milliseconds: 2400);
          await tester.pump();
          final (double, double)? later = await _readInkSpan(
            tester,
            boundaryKey,
          );
          expect(later!.$1, greaterThan(early!.$1));
          expect(later.$2, greaterThan(early.$2));
          isPlaying.value = false;
        },
        '정지 중(착지 뒤) 꼬리를 바꾸면 출발부터 다시 그려짐': () async {
          position.value = const Duration(seconds: 4);
          await tester.pump();
          expect(await _readInkSpan(tester, boundaryKey), isNull);
          notifier.updateStyle(
            (TrajectoryStyle style) =>
                style.copyWith(tail: TrajectoryTail.long),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          final (double, double)? drawing = await _readInkSpan(
            tester,
            boundaryKey,
          );
          await tester.pump(const Duration(milliseconds: 1000));
          final (double, double)? moved = await _readInkSpan(
            tester,
            boundaryKey,
          );
          expect(drawing, isNotNull);
          expect(moved!.$2, greaterThan(drawing!.$2));
          await tester.pump(const Duration(seconds: 3));
          expect(await _readInkSpan(tester, boundaryKey), isNull);
        },
      });
    },
  );
}
