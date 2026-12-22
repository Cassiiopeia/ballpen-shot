import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/domain/perspective_flight.dart';
import 'package:ballpen_shot/features/editor/application/canvas_empty_space_action.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_prediction_actions.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/flight_landing_completion.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/table_test_runner.dart';

void main() {
  late ProviderContainer container;
  late EditorNotifier notifier;

  EditorState readState() => container.read(editorProvider);

  void resetFixture() {
    container = ProviderContainer();
    addTearDown(container.dispose);
    // autoDispose 유지용 구독
    container.listen(editorProvider, (_, _) {});
    notifier = container.read(editorProvider.notifier);
  }

  testRows('되돌리기·다시 실행 표: 점 추가·이동·삭제, 스타일, 단계 상한', <String, void Function()>{
    '점을 시간순으로 정렬해 추가한다': () {
      resetFixture();
      notifier.addOrReplacePoint(
        const Duration(milliseconds: 500),
        const Offset(0.5, 0.5),
      );
      notifier.addOrReplacePoint(
        const Duration(milliseconds: 100),
        const Offset(0.1, 0.9),
      );

      expect(readState().points.map((point) => point.time.inMilliseconds), [
        100,
        500,
      ]);
      expect(readState().selectedPointIndex, 0);
      expect(readState().curve.isEmpty, isFalse);
    },
    '같은 시각에 다시 찍으면 위치만 바꾼다': () {
      resetFixture();
      notifier.addOrReplacePoint(
        const Duration(milliseconds: 100),
        const Offset(0.1, 0.1),
      );
      notifier.addOrReplacePoint(
        const Duration(milliseconds: 104),
        const Offset(0.4, 0.4),
      );

      expect(readState().points, hasLength(1));
      expect(readState().points.single.position, const Offset(0.4, 0.4));
    },
    '화면 밖 좌표는 0..1로 가둔다': () {
      resetFixture();
      notifier.addOrReplacePoint(Duration.zero, const Offset(-0.2, 1.4));
      expect(readState().points.single.position, const Offset(0, 1));
    },
    '드래그 한 번은 되돌리기 한 번으로 돌아간다': () {
      resetFixture();
      notifier.addOrReplacePoint(Duration.zero, const Offset(0.2, 0.2));
      notifier.beginPointDrag(0);
      notifier.movePoint(0, const Offset(0.3, 0.3));
      notifier.movePoint(0, const Offset(0.6, 0.6));

      expect(readState().points.single.position, const Offset(0.6, 0.6));
      notifier.undo();
      expect(readState().points.single.position, const Offset(0.2, 0.2));
    },
    '외삽 착지 끌기(#249): 꼬리만 포물선으로 다시 그리고 관측 점·시각은 그대로, 되돌리기 한 번': () {
      resetFixture();
      // 관측 0~1초, 외삽 꼬리 1~3초 (마지막 점이 착지)
      final List<TrajectoryPoint> points = <TrajectoryPoint>[
        for (int step = 0; step <= 6; step++)
          TrajectoryPoint(
            time: Duration(milliseconds: step * 500),
            position: Offset(0.2 + step * 0.05, 0.6 - step * 0.02),
          ),
      ];
      notifier.addFlights(<BallFlight>[
        BallFlight(
          points: points,
          impactTime: Duration.zero,
          isObservedTrack: true,
          extrapolatedTail: const TrajectoryExtrapolatedTail(
            start: Duration(seconds: 1),
            isLandingReached: true,
          ),
        ),
      ]);
      final BallFlight original = readState().selectedFlight!;
      expect(original.landingIndex, 6);
      expect(original.hasPointHandle(4), isFalse);
      notifier.beginPointDrag(6);
      notifier.movePoint(6, const Offset(0.5, 0.7));
      notifier.movePoint(6, const Offset(0.5, 0.8));

      final BallFlight moved = readState().selectedFlight!;
      expect(moved.points.take(3), original.points.take(3));
      expect(moved.points, hasLength(points.length));
      // 더 먼 착지는 속도를 유지해 더 늦게 닿음 (#555)
      expect(moved.points.last.time, greaterThan(points.last.time));
      expect(moved.points.last.position.dx, closeTo(0.5, 1e-9));
      expect(moved.points.last.position.dy, closeTo(0.8, 1e-9));
      // 착지 직전은 원근 감속으로 직전 구간보다 느림 (#420)
      expect(
        moved.points[6].position.dy - moved.points[5].position.dy,
        lessThan(moved.points[5].position.dy - moved.points[4].position.dy),
      );
      expect(moved.extrapolatedTail!.isLandingMoved, isTrue);
      notifier.undo();
      expect(readState().selectedFlight, original);
    },
    '3D 착지 끌기(#625): 다시 그린 꼬리의 점 수가 끄는 번호보다 줄어도 끌기가 계속 따라옴': () {
      resetFixture();
      // 피칭 웨지 비행을 세로 영상(1080x1920)에 투영: 관측 1~2.27초 + 자동 예측 꼬리 1/15초 간격
      const double width = 1080;
      const double height = 1920;
      final PerspectiveFlight truth = PerspectiveFlight(
        ballPoint: (timeSeconds: 1.0, x: 540, y: 1500),
        launchTimeSeconds: 1.0,
        speedMetersPerSecond: 45.6,
        elevationRadians: 24.2 * math.pi / 180,
        headingRadians: 0.03,
        backspinRpm: 9304,
        sideLiftRatio: 0.05,
        horizonY: 900,
        focalLengthPixels: 1.3 * 1080,
        cameraHeightMeters: 1.3,
        frameWidth: width,
      );
      TrajectoryPoint stored(double seconds) {
        final ({double x, double y}) pixel = truth.positionAt(seconds)!;
        return TrajectoryPoint(
          time: Duration(microseconds: (seconds * 1e6).round()),
          position: Offset(pixel.x / width, pixel.y / height),
        );
      }

      final double landingSeconds = truth.landingTimeSeconds - 1e-6;
      final List<TrajectoryPoint> points = <TrajectoryPoint>[
        const TrajectoryPoint(
          time: Duration(seconds: 1),
          position: Offset(540 / width, 1500 / height),
        ),
        for (int frame = 2; frame <= 38; frame++) stored(1 + frame / 30),
        for (
          double seconds = 1 + 40 / 30;
          seconds < landingSeconds;
          seconds += 1 / 15
        )
          stored(seconds),
        stored(landingSeconds),
      ];
      notifier.addFlights(<BallFlight>[
        BallFlight(
          points: points,
          impactTime: const Duration(seconds: 1),
          isObservedTrack: true,
          extrapolatedTail: TrajectoryExtrapolatedTail(
            start: points[37].time,
            isLandingReached: true,
          ),
        ),
      ]);
      final int landingIndex = readState().selectedFlight!.landingIndex!;
      notifier.beginPointDrag(landingIndex);
      // 가까운 착지 > 꼬리 짧아져 점 수 < 끄는 번호 > 한 번 더 끌어도 따라옴
      for (final Offset target in <Offset>[
        Offset.lerp(points.last.position, points.first.position, 0.5)!,
        Offset.lerp(points.last.position, points.first.position, 0.6)!,
      ]) {
        notifier.movePoint(
          landingIndex,
          target,
          videoAspectRatio: width / height,
        );
        expect(readState().points.last.position, target);
      }
      expect(readState().points.length, lessThan(landingIndex));
      notifier.endPointDrag();
      // 되돌린 타구에서 그 번호가 손잡이 없는 예측 점이면 선택 해제 (#665)
      final int movedLandingIndex = readState().selectedPointIndex!;
      notifier.undo();
      final BallFlight restored = readState().selectedFlight!;
      final int? keptIndex = readState().selectedPointIndex;
      expect(movedLandingIndex, greaterThan(0));
      expect(keptIndex == null || restored.hasPointHandle(keptIndex), isTrue);
    },
    '착지 끌기(#312): 꼬리 없는 관측 타구는 끝 뒤에 착지 꼬리를 붙이고 관측 점은 그대로, 원래대로 복원은 꼬리까지 걷어 냄':
        () {
          resetFixture();
          // 관측 0~0.6초 오르는 중에 끊김 (외삽 꼬리 없음)
          final List<TrajectoryPoint> points = <TrajectoryPoint>[
            for (int step = 0; step <= 3; step++)
              TrajectoryPoint(
                time: Duration(milliseconds: step * 200),
                position: Offset(0.2 + step * 0.05, 0.7 - step * 0.08),
              ),
          ];
          notifier.addFlights(<BallFlight>[
            BallFlight(
              points: points,
              impactTime: Duration.zero,
              isObservedTrack: true,
            ),
          ]);
          final BallFlight original = readState().selectedFlight!;
          expect(original.landingIndex, 3);
          notifier.beginPointDrag(3);
          notifier.movePoint(3, const Offset(0.7, 0.8));
          notifier.movePoint(3, const Offset(0.75, 0.85));
          notifier.endPointDrag();

          final BallFlight moved = readState().selectedFlight!;
          expect(moved.points.take(4), points);
          expect(moved.points.last.position, const Offset(0.75, 0.85));
          expect(moved.extrapolatedTail!.start, points.last.time);
          expect(moved.isLandingMoved && moved.isLandingEnd, isTrue);
          expect(moved.hasPointHandle(3), isTrue);
          expect(readState().selectedPointIndex, moved.landingIndex);
          notifier.restoreSelectedFlightToAuto();
          expect(readState().selectedFlight, original);
        },
    '착지 옮기기(#312): 못 닿은 꼬리는 휘어 착지로 표시, 직접 찍은 끝은 점만 옮김, 착지 선택 중 빈 곳 탭은 선택 해제만 (#371)':
        () {
          resetFixture();
          notifier.addFlights(<BallFlight>[
            BallFlight(
              points: <TrajectoryPoint>[
                for (int step = 0; step <= 4; step++)
                  TrajectoryPoint(
                    time: Duration(milliseconds: step * 500),
                    position: Offset(0.2 + step * 0.1, 0.6 - step * 0.05),
                  ),
              ],
              impactTime: Duration.zero,
              isObservedTrack: true,
              extrapolatedTail: const TrajectoryExtrapolatedTail(
                start: Duration(seconds: 1),
                isLandingReached: false,
              ),
            ),
          ]);
          expect(readState().selectedFlight!.isLandingEnd, isFalse);
          notifier.movePoint(4, const Offset(0.6, 0.9));
          final BallFlight bent = readState().selectedFlight!;
          expect(bent.points.last.position.dx, closeTo(0.6, 1e-9));
          expect(bent.points.last.position.dy, closeTo(0.9, 1e-9));
          expect(
            bent.extrapolatedTail!.isLandingReached && bent.isLandingEnd,
            isTrue,
          );

          // 직접 찍은 타구: 끝 점이 착지, 끌면 그 점만
          resetFixture();
          notifier.addOrReplacePoint(Duration.zero, const Offset(0.2, 0.8));
          notifier.addOrReplacePoint(
            const Duration(seconds: 1),
            const Offset(0.4, 0.3),
          );
          notifier.movePoint(1, const Offset(0.5, 0.35));
          // 길이 0 꼬리로 사용자가 정한 착지 표시 (#326 자동 예측이 덮지 않음)
          expect(readState().selectedFlight!.isLandingMoved, isTrue);
          expect(readState().selectedFlight!.observedPoints.length, 2);
          expect(readState().points.last.position, const Offset(0.5, 0.35));
          expect(readState().selectedPointIndex, 1);
          expect(
            CanvasEmptySpaceAction.resolveTap(readState()),
            CanvasEmptySpaceAction.deselectFlight,
          );
        },
    '예측 꼬리(#326): 자동 완성 교체는 되돌리기·변경 표시 없음, 꼬리 모양 점 끌면 꼬리 안쪽만 휨, 꼬리 뒤에 찍으면 자동 꼬리를 걷어 냄':
        () {
          resetFixture();
          // 관측 0~0.4초 상승 5점 + 자동 완성 꼬리 0.5~1.5초 (0.9초 꼭대기)
          final List<TrajectoryPoint> observed = <TrajectoryPoint>[
            for (int step = 0; step <= 4; step++)
              TrajectoryPoint(
                time: Duration(milliseconds: step * 100),
                position: Offset(0.2 + step * 0.02, 0.8 - step * 0.08),
              ),
          ];
          notifier.addFlights(<BallFlight>[BallFlight(points: observed)]);
          final BallFlight before = readState().selectedFlight!;
          final BallFlight completed = before.withPoints(
            <TrajectoryPoint>[
              ...observed,
              for (int step = 5; step <= 15; step++)
                TrajectoryPoint(
                  time: Duration(milliseconds: step * 100),
                  position: Offset(
                    0.2 + step * 0.02,
                    0.2 + 0.03 * (step - 9) * (step - 9),
                  ),
                ),
            ],
            replacedTail: const TrajectoryExtrapolatedTail(
              start: Duration(milliseconds: 400),
              isLandingReached: true,
            ),
          );
          final bool canUndoBefore = readState().canUndo;
          notifier.applyCompletedFlight(before, completed);
          expect(readState().selectedFlight, completed);
          expect(readState().canUndo, canUndoBefore);
          expect(readState().selectedFlight!.observedPoints, observed);

          // 예측 구간 손잡이는 착지만 (공이 안 보이는 구간에 앱이 정한 점은 숨김, #625)
          for (int index = 5; index < completed.points.length; index++) {
            expect(
              completed.hasPointHandle(index),
              index == completed.landingIndex,
            );
          }

          // 꼬리 시각 뒤에 점을 찍으면 자동 꼬리를 걷어 내고 새 점이 관측 끝
          notifier.addOrReplacePoint(
            const Duration(milliseconds: 500),
            const Offset(0.3, 0.4),
          );
          expect(readState().selectedFlight!.extrapolatedTail, isNull);
          expect(readState().points, hasLength(6));
        },
    '예측 삭제(#371): 착지·예측 안쪽 점을 지우면 예측 구간 전체, 자동 완성 제외·저장 유지, 되돌리기·착지 예측으로 복구':
        () {
          resetFixture();
          final List<TrajectoryPoint> observed = <TrajectoryPoint>[
            for (int step = 0; step <= 4; step++)
              TrajectoryPoint(
                time: Duration(milliseconds: step * 100),
                position: Offset(0.2 + step * 0.02, 0.8 - step * 0.08),
              ),
          ];
          notifier.addFlights(<BallFlight>[
            BallFlight(points: observed, impactTime: Duration.zero),
          ]);
          final BallFlight completed = readState().selectedFlight!.withPoints(
            <TrajectoryPoint>[
              ...observed,
              for (int step = 5; step <= 9; step++)
                TrajectoryPoint(
                  time: Duration(milliseconds: step * 100),
                  position: Offset(0.2 + step * 0.02, 0.2 + step * 0.01),
                ),
            ],
            replacedTail: const TrajectoryExtrapolatedTail(
              start: Duration(milliseconds: 400),
              isLandingReached: true,
            ),
          );
          notifier.applyCompletedFlight(readState().selectedFlight!, completed);
          for (final int pointIndex in <int>[
            completed.landingIndex!,
            completed.landingIndex! - 2,
          ]) {
            notifier.removePoint(pointIndex);
            final BallFlight removed = readState().selectedFlight!;
            expect(removed.points, observed);
            expect(removed.isPredictionRemoved, isTrue);
            expect(removed.isLandingEnd, isFalse);
            expect(FlightLandingCompletion.isEligible(removed), isFalse);
            expect(BallFlight.fromJson(removed.toJson()), removed);
            expect(readState().selectedPointIndex, isNull);
            notifier.undo();
            expect(readState().selectedFlight, completed);
            notifier.selectFlight(0);
          }
          notifier.removePoint(completed.landingIndex!);
          expect(
            EditorPredictionActions.canRestore(
              notifier,
              readState().selectedFlight,
            ),
            isTrue,
          );
          EditorPredictionActions.restore(notifier, readState());
          expect(readState().selectedFlight, completed);
          // 지운 뒤 관측 점을 지우거나 이어 찍어도 지운 상태 유지
          notifier.removePoint(completed.landingIndex!);
          notifier.addOrReplacePoint(
            const Duration(milliseconds: 600),
            const Offset(0.3, 0.4),
          );
          expect(readState().points, hasLength(6));
          expect(readState().selectedFlight!.isPredictionRemoved, isTrue);
          // 착지를 끌면 관측 점 뒤에 새 착지 (관측 점 그대로)
          notifier.beginPointDrag(5);
          notifier.movePoint(5, const Offset(0.5, 0.8));
          notifier.endPointDrag();
          expect(
            readState().points.take(6).last.position,
            const Offset(0.3, 0.4),
          );
          expect(readState().selectedFlight!.isPredictionRemoved, isFalse);
        },
    '삭제와 되돌리기, 다시 실행': () {
      resetFixture();
      notifier.addOrReplacePoint(Duration.zero, const Offset(0.2, 0.2));
      notifier.removePoint(0);
      expect(readState().points, isEmpty);

      notifier.undo();
      expect(readState().points, hasLength(1));
      expect(readState().canRedo, isTrue);

      notifier.redo();
      expect(readState().points, isEmpty);
      expect(readState().canRedo, isFalse);
    },
    '자르기 구간(#415): 지정은 저장 안 한 변경, 되돌리면 전체로, 같은 값은 기록 안 함': () {
      resetFixture();
      final ShotTrimRange trim = ShotTrimRange.clamped(
        start: const Duration(seconds: 2),
        end: const Duration(seconds: 6),
        videoDuration: const Duration(seconds: 10),
      )!;
      notifier.setTrim(trim);
      expect(readState().trim, trim);
      expect(readState().hasUnsavedChanges, isTrue);
      expect(readState().currentContent.trim, trim);

      notifier.setTrim(trim);
      notifier.undo();
      expect(readState().trim, isNull);
      expect(readState().hasUnsavedChanges, isFalse);
      expect(readState().canUndo, isFalse);

      notifier.redo();
      expect(readState().trim, trim);
    },
    '스타일을 직접 바꾸면 프리셋 선택이 풀리고 되돌리면 복원된다': () {
      resetFixture();
      notifier.updateStyle((style) => style.copyWith(thickness: 5));
      expect(readState().selectedPresetId, isNull);
      expect(readState().style.thickness, 5);

      notifier.undo();
      expect(readState().selectedPresetId, trajectoryPresets.first.id);
    },
    '되돌리기는 최대 단계까지만 보관한다': () {
      resetFixture();
      for (
        var count = 0;
        count < EditorNotifier.maximumUndoDepth + 10;
        count++
      ) {
        notifier.addOrReplacePoint(
          Duration(milliseconds: count * 100),
          const Offset(0.5, 0.5),
        );
      }
      var undoCount = 0;
      while (readState().canUndo) {
        notifier.undo();
        undoCount++;
      }
      expect(undoCount, EditorNotifier.maximumUndoDepth);
    },
    '새 영상: 손대지 않은 분석 결과는 점 선택으로 편집이 되지 않고, 점을 옮기거나 스타일을 바꾸면 편집(#385)': () {
      resetFixture();
      notifier.addFlights(<BallFlight>[
        BallFlight(
          impactTime: Duration.zero,
          points: const <TrajectoryPoint>[
            TrajectoryPoint(time: Duration.zero, position: Offset(0.2, 0.8)),
            TrajectoryPoint(
              time: Duration(seconds: 1),
              position: Offset(0.8, 0.4),
            ),
          ],
        ),
      ], shouldSelectAdded: false);
      expect(readState().hasUnsavedChanges, isTrue);
      expect(notifier.hasOnlyUntouchedAutoResults, isTrue);

      notifier.selectFlight(0);
      notifier.selectPoint(1);
      expect(notifier.hasOnlyUntouchedAutoResults, isTrue);

      // 프리셋을 골라도 착지 후 페이드 선택은 유지 (#567)
      notifier.updateStyle((style) => style.copyWith(isFadeOutEnabled: true));
      notifier.undo();
      notifier.updateStyle((style) => style.copyWith(isFadeOutEnabled: true));
      notifier.applyPreset(trajectoryPresets.last);
      expect(container.read(editorProvider).style.isFadeOutEnabled, isTrue);
      notifier.undo();
      notifier.undo();
      notifier.applyPreset(trajectoryPresets.last);
      expect(notifier.hasOnlyUntouchedAutoResults, isFalse);
      notifier.undo();
      expect(notifier.hasOnlyUntouchedAutoResults, isTrue);

      notifier.beginPointDrag(1);
      notifier.movePoint(1, const Offset(0.7, 0.4));
      expect(notifier.hasOnlyUntouchedAutoResults, isFalse);
    },
  });
}
