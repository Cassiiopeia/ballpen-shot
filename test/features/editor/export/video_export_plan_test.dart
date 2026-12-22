import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/application/video_export_plan.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/shot_overlay/application/overlay_fade_window.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_number_window.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_number_settings.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_extrapolated_tail.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_virtual_span.dart';

import 'video_export_test_support.dart';
import '../../../support/table_test_runner.dart';

const Duration _videoDuration = Duration(seconds: 4);

VideoExportPlan _buildPlan({
  List<BallFlight>? flights,
  TrajectoryStyle style = TrajectoryStyle.fallback,
  bool isFullPathVisible = false,
  double videoFramesPerSecond = 30,
  List<ShotNumberWindow> numberWindows = const <ShotNumberWindow>[],
  OverlayFadeWindow? scorecardWindow,
}) {
  return VideoExportPlan.build(
    numberWindows: numberWindows,
    scorecardWindow: scorecardWindow,
    flights: flights ?? <BallFlight>[createTestFlight()],
    style: style,
    isFullPathVisible: isFullPathVisible,
    videoDuration: _videoDuration,
    videoFramesPerSecond: videoFramesPerSecond,
    fadeOutDuration: TrajectoryFadeOut.duration,
  );
}

void main() {
  final TrajectoryStyle fadingStyle = TrajectoryStyle.fallback.copyWith(
    isFadeOutEnabled: true,
  );
  final TrajectoryStyle holdingStyle = TrajectoryStyle.fallback.copyWith(
    isFadeOutEnabled: false,
  );

  testRows(
    '내보내기 계획 표: 빈 계획, 페이드, 유지, 전체 경로, 여러 타구, 영상 끝 연장, 배속',
    <String, void Function()>{
      '궤적이 없으면 빈 계획': () {
        expect(_buildPlan(flights: <BallFlight>[]).isEmpty, isTrue);
        expect(_buildPlan(flights: <BallFlight>[BallFlight()]).isEmpty, isTrue);
      },
      '페이드 아웃 켬: 첫 점부터 마지막 점 + 1800ms(유지 1s + 지우기 최대 0.8s)까지 같은 간격으로 나눔': () {
        final VideoExportPlan plan = _buildPlan(style: fadingStyle);

        expect(plan.slots.first.startTime, const Duration(seconds: 1));
        // 1.0s ~ 3.3s (점 구간 0.5s + 페이드 1.8s) / 30fps
        expect(plan.slots.last.endTime, const Duration(milliseconds: 3300));
        expect(plan.slots.length, closeTo(69, 1));
        for (var index = 1; index < plan.slots.length; index++) {
          // 구간이 빈틈·겹침 없이 이어짐
          expect(plan.slots[index].startTime, plan.slots[index - 1].endTime);
        }
      },
      '영상 프레임마다 한 장, 그 프레임 시각의 모습, 타구 앞 프레임에는 없음 (30·60fps, #532)': () {
        for (final double fps in <double>[30, 29.93, 60]) {
          final VideoExportPlan plan = _buildPlan(
            style: fadingStyle,
            videoFramesPerSecond: fps,
          );
          final double period = 1e6 / fps.roundToDouble();
          // 타구 1.0s ~ 3.3s 의 모든 프레임 (앞 프레임은 없음)
          for (int frame = 0; frame * period < 3.29e6; frame++) {
            final Duration time = Duration(
              microseconds: (frame * period).round(),
            );
            final Iterable<OverlayFrameSlot> shown = plan.slots.where(
              (OverlayFrameSlot slot) =>
                  slot.startTime <= time && time < slot.endTime,
            );
            expect(shown.length, time < const Duration(seconds: 1) ? 0 : 1);
            if (shown.isNotEmpty) expect(shown.single.sampleTime, time);
          }
        }
      },
      '페이드 아웃 끄면 마지막 모습이 영상 끝까지 남는 유지 구간 하나가 붙음': () {
        final VideoExportPlan plan = _buildPlan(style: holdingStyle);

        expect(plan.slots.last.endTime, _videoDuration);
        // 착지 1.5s + 착지 자리 등장 0.5s (#646)
        expect(plan.slots.last.startTime, const Duration(milliseconds: 2000));
        // 유지 구간은 착지 자리가 자리 잡은 시각의 모습
        expect(plan.slots.last.sampleTime, const Duration(milliseconds: 2000));
      },
      '착지 효과·흐름(#251)은 끝날 때까지 움직임 구간, 그 뒤 유지 구간 (편집 화면과 같은 끝 모습)': () {
        final VideoExportPlan ripplePlan = _buildPlan(
          style: holdingStyle.copyWith(
            landingEffect: TrajectoryLandingEffect.ripple,
          ),
        );
        // 착지 1.5s + 파동 0.9s
        expect(
          ripplePlan.slots.last.startTime,
          const Duration(milliseconds: 2400),
        );
        expect(ripplePlan.slots.last.endTime, _videoDuration);
        // 끝이 착지가 아니면 착지 효과 없음 (착지 전에 자른 외삽 꼬리), 끝이 가상 구간이어도 착지 효과 (#326)
        final BallFlight testFlight = createTestFlight();
        for (final (BallFlight flight, Duration lastStart)
            in <(BallFlight, Duration)>[
              (
                testFlight.withPoints(
                  testFlight.points,
                  replacedTail: const TrajectoryExtrapolatedTail(
                    start: Duration(milliseconds: 1250),
                    isLandingReached: false,
                  ),
                ),
                const Duration(milliseconds: 1500),
              ),
              (
                BallFlight(
                  points: testFlight.points,
                  virtualSpans: const <TrajectoryVirtualSpan>[
                    TrajectoryVirtualSpan(
                      start: Duration(milliseconds: 1250),
                      end: Duration(milliseconds: 1500),
                    ),
                  ],
                ),
                const Duration(milliseconds: 2400),
              ),
            ]) {
          final VideoExportPlan plan = _buildPlan(
            flights: <BallFlight>[flight],
            style: holdingStyle.copyWith(
              landingEffect: TrajectoryLandingEffect.ripple,
            ),
          );
          expect(plan.slots.last.startTime, lastStart);
        }
        final VideoExportPlan flowPlan = _buildPlan(
          style: holdingStyle.copyWith(isFlowEnabled: true),
        );
        // 출발 1.0s + 흐름 2바퀴(비행 0.5s를 덮는 1바퀴 + 착지 뒤 1바퀴) x 1.4s
        expect(
          flowPlan.slots.last.startTime,
          const Duration(milliseconds: 3800),
        );
      },
      '수치(#321): 착지까지 프레임마다 올라가고 뒤는 한 장, 착지 전에 잘린 선은 비행 시간 없음': () {
        const ShotNumberSettings numbers = ShotNumberSettings(
          isFlightTimeVisible: true,
        );
        final BallFlight flight = createTestFlight().withRecord(
          carryDistance: () =>
              const FlightDistance(distance: 200, unit: DistanceUnit.meter),
        );
        final ShotNumberWindow window = ShotNumberWindow.windowsOf(<BallFlight>[
          flight,
        ], numbers).single;
        expect(window.flightTime, const Duration(milliseconds: 500));
        expect(window.progressAt(const Duration(milliseconds: 1250)), 0.5);
        final VideoExportPlan plan = _buildPlan(
          flights: <BallFlight>[flight],
          style: fadingStyle,
          numberWindows: <ShotNumberWindow>[window],
        );
        // 선이 사라진 뒤(3.3s)에도 최종 값 한 장이 영상 끝까지
        expect(plan.slots.last.endTime, _videoDuration);
        expect(plan.slots.last.startTime, const Duration(milliseconds: 3300));
        final BallFlight cutFlight = createTestFlight().withPoints(
          createTestFlight().points,
          replacedTail: const TrajectoryExtrapolatedTail(
            start: Duration(milliseconds: 1250),
            isLandingReached: false,
          ),
        );
        expect(
          ShotNumberWindow.windowsOf(<BallFlight>[cutFlight], numbers),
          isEmpty,
        );
      },
      '스코어 표시(#322): 궤적 없이도 계획, 영상 전체는 한 장, 줄인 구간은 페이드만 프레임마다': () {
        final VideoExportPlan whole = _buildPlan(
          flights: <BallFlight>[],
          scorecardWindow: const OverlayFadeWindow(),
        );
        expect(whole.slots.single.endTime, _videoDuration);
        final VideoExportPlan limited = _buildPlan(
          flights: <BallFlight>[],
          scorecardWindow: const OverlayFadeWindow(
            start: Duration(seconds: 1),
            end: Duration(seconds: 3),
          ),
        );
        expect(limited.slots.first.startTime, const Duration(seconds: 1));
        expect(limited.slots.last.endTime, const Duration(seconds: 3));
        expect(limited.slots.length, closeTo(17, 2));
      },
      '전체 경로 고정이면 영상 전체에 같은 그림 한 장': () {
        final VideoExportPlan plan = _buildPlan(isFullPathVisible: true);

        expect(plan.slots, hasLength(1));
        expect(plan.slots.single.startTime, Duration.zero);
        expect(plan.slots.single.endTime, _videoDuration);
      },
      '짧은 꼬리는 착지 뒤 꼬리가 따라와 사라질 때까지만 (끝 모습 유지 구간 없음)': () {
        final VideoExportPlan plan = _buildPlan(
          style: holdingStyle.copyWith(tail: TrajectoryTail.short),
        );

        expect(
          plan.slots.last.endTime.inMilliseconds,
          inExclusiveRange(1500, 1700),
        );
      },
      '타구가 여럿이면 가장 이른 시작부터 가장 늦은 끝까지': () {
        final VideoExportPlan plan = _buildPlan(
          style: fadingStyle,
          flights: <BallFlight>[
            createTestFlight(startTime: const Duration(milliseconds: 1800)),
            createTestFlight(startTime: const Duration(milliseconds: 500)),
          ],
        );

        expect(plan.slots.first.startTime, const Duration(milliseconds: 500));
        // 늦은 타구 끝 2.3s + 페이드 1.8s > 영상 끝 4s에서 멈춤
        expect(plan.slots.last.endTime, const Duration(seconds: 4));
      },
      '영상 프레임률이 낮으면 그 값으로 나눔': () {
        final VideoExportPlan plan = _buildPlan(
          style: fadingStyle,
          videoFramesPerSecond: 10,
        );

        expect(plan.slots.length, closeTo(23, 1));
      },
      '긴 구간은 최대 장수를 넘지 않게 간격을 넓힘': () {
        final VideoExportPlan plan = VideoExportPlan.build(
          flights: <BallFlight>[createTestFlight(startTime: Duration.zero)],
          style: fadingStyle,
          isFullPathVisible: false,
          videoDuration: const Duration(minutes: 5),
          videoFramesPerSecond: 30,
          // 구간이 아주 긴 경우를 만들기 위해 페이드 시간을 늘림
          fadeOutDuration: const Duration(minutes: 4),
        );

        expect(
          plan.slots.length,
          lessThanOrEqualTo(VideoExportPlan.maximumOverlayFrameCount),
        );
        expect(
          plan.slots.last.endTime,
          const Duration(minutes: 4, milliseconds: 500),
        );
      },
      '영상 끝을 넘는 궤적: 마지막 프레임을 남은 길이만큼 늘려 착지까지 계획 (#84)': () {
        VideoExportPlan planWith(TrajectoryStyle style) => _buildPlan(
          style: style,
          flights: <BallFlight>[
            createTestFlight(startTime: const Duration(milliseconds: 3600)),
          ],
        );

        // 궤적 끝 4.1s, 영상 4s > 0.1s 늘림 + 착지 모습 0.7s (#532)
        final VideoExportPlan plan = planWith(holdingStyle);
        expect(plan.lastFrameHoldDuration, const Duration(milliseconds: 800));
        expect(plan.slots.last.endTime, const Duration(milliseconds: 4800));
        // 마지막 그림은 착지한 모습
        expect(plan.slots.last.sampleTime, const Duration(milliseconds: 4100));

        // 페이드 아웃: 착지 4.1s + 유지 1s + 지우기 0.5s까지 늘림 (#545)
        expect(
          planWith(fadingStyle).lastFrameHoldDuration,
          const Duration(milliseconds: 1600),
        );
      },
      '남은 길이가 1.2초를 넘으면 늘리는 시간은 1.2초, 그림 시각은 착지까지 압축해 진행': () {
        final VideoExportPlan plan = _buildPlan(
          style: holdingStyle,
          flights: <BallFlight>[
            createTestFlight(startTime: const Duration(milliseconds: 5000)),
            createTestFlight(startTime: const Duration(milliseconds: 3500)),
            BallFlight(
              points: <TrajectoryPoint>[
                TrajectoryPoint(
                  time: const Duration(milliseconds: 3500),
                  position: const Offset(0.2, 0.8),
                ),
                TrajectoryPoint(
                  time: const Duration(milliseconds: 6000),
                  position: const Offset(0.8, 1.4),
                ),
              ],
            ),
          ],
        );

        expect(plan.lastFrameHoldDuration, const Duration(milliseconds: 1900));
        expect(plan.slots.last.endTime, const Duration(milliseconds: 5900));
        // 마지막 그림 시각은 착지(6s)
        expect(plan.slots.last.sampleTime, const Duration(seconds: 6));
      },
      '자르기(#415): 구간 밖 구간은 버리고 경계로 자른 뒤 시작을 0으로 당김, 끝을 자르면 늘임 없음, 배속은 자른 뒤 적용':
          () {
            final ShotTrimRange trim = ShotTrimRange.clamped(
              start: const Duration(milliseconds: 1500),
              end: const Duration(milliseconds: 2500),
              videoDuration: _videoDuration,
            )!;
            VideoExportPlan buildTrimmed(
              List<BallFlight> flights,
              double speed,
            ) => VideoExportPlan.build(
              flights: flights,
              style: holdingStyle,
              isFullPathVisible: false,
              videoDuration: _videoDuration,
              videoFramesPerSecond: 30,
              fadeOutDuration: TrajectoryFadeOut.duration,
              playbackSpeedFactor: speed,
              trim: trim,
            );
            final VideoExportPlan plan = buildTrimmed(<BallFlight>[
              createTestFlight(),
            ], 1);

            expect(plan.slots, isNotEmpty);
            expect(plan.slots.first.startTime, Duration.zero);
            expect(plan.slots.last.endTime, trim.duration);
            // 그림 시각은 원본 시각 그대로 (구간 안)
            for (final OverlayFrameSlot slot in plan.slots) {
              expect(slot.sampleTime, greaterThanOrEqualTo(trim.start));
              expect(slot.sampleTime, lessThanOrEqualTo(trim.end));
            }
            // 끝을 자르면 영상 끝 뒤 늘임 없음
            expect(
              buildTrimmed(<BallFlight>[
                createTestFlight(startTime: const Duration(milliseconds: 3600)),
              ], 1).lastFrameHoldDuration,
              Duration.zero,
            );
            // 구간 안에 그림이 없으면 빈 계획, 배속 0.5는 길이가 두 배
            expect(
              buildTrimmed(<BallFlight>[
                createTestFlight(startTime: const Duration(milliseconds: 3000)),
              ], 1).isEmpty,
              isTrue,
            );
            expect(
              buildTrimmed(<BallFlight>[
                createTestFlight(),
              ], 0.5).slots.last.endTime,
              trim.duration * 2,
            );
          },
      '영상 안에서 끝나는 궤적은 늘리지 않음': () {
        expect(_buildPlan().lastFrameHoldDuration, Duration.zero);
      },
      '배속이 느리면 늘리는 시간도 출력 시간으로 늘어남': () {
        final VideoExportPlan plan = VideoExportPlan.build(
          flights: <BallFlight>[
            createTestFlight(startTime: const Duration(milliseconds: 3600)),
          ],
          style: fadingStyle,
          isFullPathVisible: false,
          videoDuration: _videoDuration,
          videoFramesPerSecond: 30,
          fadeOutDuration: TrajectoryFadeOut.duration,
          playbackSpeedFactor: 0.5,
        );

        expect(plan.lastFrameHoldDuration, const Duration(milliseconds: 3200));
        expect(plan.slots.last.endTime, const Duration(milliseconds: 11200));
      },
      '전체 경로 고정도 늘린 시간까지 한 장으로 덮음': () {
        final VideoExportPlan plan = _buildPlan(
          isFullPathVisible: true,
          flights: <BallFlight>[
            createTestFlight(startTime: const Duration(milliseconds: 3600)),
          ],
        );

        expect(plan.slots.single.endTime, const Duration(milliseconds: 4800));
      },
      '첫 점이 영상 길이 이후면 빈 계획': () {
        final VideoExportPlan plan = _buildPlan(
          flights: <BallFlight>[
            createTestFlight(startTime: const Duration(seconds: 9)),
          ],
        );

        expect(plan.isEmpty, isTrue);
      },
    },
  );
}
