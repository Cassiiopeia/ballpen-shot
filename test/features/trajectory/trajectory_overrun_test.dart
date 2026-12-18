import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/application/trajectory_draw_clock.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_overrun.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import '../../support/table_test_runner.dart';

const Duration _videoDuration = Duration(seconds: 4);

BallFlight _flightEndingAt(Duration endTime) => BallFlight(
  points: <TrajectoryPoint>[
    const TrajectoryPoint(
      time: Duration(seconds: 3),
      position: ui.Offset(0.4, 0.8),
    ),
    TrajectoryPoint(
      time:
          Duration(milliseconds: 3000) +
          (endTime - const Duration(seconds: 3)) ~/ 2,
      position: const ui.Offset(0.5, -0.4),
    ),
    TrajectoryPoint(time: endTime, position: const ui.Offset(0.6, 0.6)),
  ],
);

void main() {
  testWidgets('영상 끝·화면 밖: 남은 길이, 그리기 시각, 착지, 가장자리 하강', (
    WidgetTester tester,
  ) async {
    await runRows(<String, FutureOr<void> Function()>{
      '영상 안에서 끝나면 없음, 넘으면 남은 길이(최대 1.2초)': () {
        expect(
          TrajectoryOverrun.measure(
            flights: <BallFlight>[_flightEndingAt(const Duration(seconds: 4))],
            videoDuration: _videoDuration,
            isFadeOutEnabled: false,
          ).isActive,
          isFalse,
        );
        final TrajectoryOverrun short = TrajectoryOverrun.measure(
          flights: <BallFlight>[
            _flightEndingAt(const Duration(milliseconds: 4500)),
          ],
          videoDuration: _videoDuration,
          isFadeOutEnabled: false,
        );
        expect(short.holdDuration, const Duration(milliseconds: 500));
        final TrajectoryOverrun long = TrajectoryOverrun.measure(
          flights: <BallFlight>[_flightEndingAt(const Duration(seconds: 8))],
          videoDuration: _videoDuration,
          isFadeOutEnabled: false,
        );
        expect(long.holdDuration, TrajectoryOverrun.maximumHoldDuration);
        expect(long.remainingDuration, const Duration(seconds: 4));
      },
      '재생 시각 > 그리기 시각: 영상 안은 그대로, 유지 끝에서 착지 시각': () {
        final TrajectoryOverrun overrun = TrajectoryOverrun.measure(
          flights: <BallFlight>[_flightEndingAt(const Duration(seconds: 8))],
          videoDuration: _videoDuration,
          isFadeOutEnabled: false,
        );
        expect(
          overrun.toDrawTime(const Duration(seconds: 2)),
          const Duration(seconds: 2),
        );
        expect(
          overrun.toDrawTime(
            _videoDuration + const Duration(milliseconds: 600),
          ),
          const Duration(seconds: 6),
        );
        expect(
          overrun.toDrawTime(_videoDuration + const Duration(seconds: 5)),
          const Duration(seconds: 8),
        );
      },
      '페이드 아웃: 지우기 끝까지 멈춤 연장, 착지 뒤는 실시간': () {
        // 착지 8초(유지 1.2초 압축) 뒤 유지 1초 + 지우기 0.8초
        final TrajectoryOverrun long = TrajectoryOverrun.measure(
          flights: <BallFlight>[_flightEndingAt(const Duration(seconds: 8))],
          videoDuration: _videoDuration,
          isFadeOutEnabled: true,
        );
        expect(long.holdDuration, const Duration(seconds: 3));
        expect(
          long.toDrawTime(_videoDuration + const Duration(seconds: 2)),
          const Duration(milliseconds: 8800),
        );
        // 영상 안 착지(3.5초): 지우기 끝 5초까지
        final TrajectoryOverrun inside = TrajectoryOverrun.measure(
          flights: <BallFlight>[
            _flightEndingAt(const Duration(milliseconds: 3500)),
          ],
          videoDuration: _videoDuration,
          isFadeOutEnabled: true,
        );
        expect(inside.holdDuration, const Duration(seconds: 1));
        expect(inside.landingHoldDuration, Duration.zero);
      },
      '재생으로 영상 끝에 닿으면 남은 궤적을 진행, 탐색으로 닿으면 한 번에 착지': () async {
        final ValueNotifier<Duration> position = ValueNotifier<Duration>(
          Duration.zero,
        );
        final ValueNotifier<bool> isPlaying = ValueNotifier<bool>(true);
        final TrajectoryDrawClock clock =
            TrajectoryDrawClock(
              position: position,
              isPlaying: isPlaying,
              tickerProvider: const TestVSync(),
            )..updateOverrun(
              TrajectoryOverrun.measure(
                flights: <BallFlight>[
                  _flightEndingAt(const Duration(seconds: 8)),
                ],
                videoDuration: _videoDuration,
                isFadeOutEnabled: false,
              ),
            );
        addTearDown(clock.dispose);

        position.value = const Duration(milliseconds: 3900);
        expect(clock.value, const Duration(milliseconds: 3900));
        position.value = _videoDuration;
        expect(clock.isTailRunning, isTrue);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
        expect(clock.value, greaterThan(const Duration(seconds: 5)));
        expect(clock.value, lessThan(const Duration(seconds: 8)));
        await tester.pump(const Duration(seconds: 2));
        expect(clock.value, const Duration(seconds: 8));
        expect(clock.isTailRunning, isFalse);

        // 처음으로 > 탐색으로 끝
        position.value = const Duration(seconds: 1);
        isPlaying.value = false;
        expect(clock.value, const Duration(seconds: 1));
        position.value = _videoDuration;
        expect(clock.isTailRunning, isFalse);
        expect(clock.value, const Duration(seconds: 8));
      },
      '화면 위 밖으로 나간 정점: 그려도 가장자리 안만 칠하고 다시 들어오는 하강이 이어짐': () async {
        final BallFlight flight = _flightEndingAt(const Duration(seconds: 5));
        const int width = 100;
        const int height = 100;
        late ByteData pixels;
        await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
          final ui.PictureRecorder recorder = ui.PictureRecorder();
          TrajectoryPainter(
            curve: flight.curve,
            style: TrajectoryStyle.fallback.copyWith(isFadeOutEnabled: false),
            readPosition: () => const Duration(seconds: 5),
            isFullPathVisible: true,
            repaint: Listenable.merge(const <Listenable>[]),
          ).paint(ui.Canvas(recorder), const ui.Size(100, 100));
          final ui.Image image = await recorder.endRecording().toImage(
            width,
            height,
          );
          pixels = (await image.toByteData())!;
        });
        int drawnRowCount(int fromRow, int toRow) {
          int count = 0;
          for (int row = fromRow; row < toRow; row++) {
            for (int column = 0; column < width; column++) {
              if (pixels.getUint8((row * width + column) * 4 + 3) > 0) {
                count++;
                break;
              }
            }
          }
          return count;
        }

        // 위쪽 가장자리 근처(행 0~5)에 하강이 다시 들어온 선이 있고, 아래쪽에도 선이 있음
        expect(drawnRowCount(0, 6), greaterThan(0));
        expect(drawnRowCount(50, 100), greaterThan(0));
      },
    });
  });
}
