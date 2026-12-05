import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/domain/aligned_region_plane.dart';
import 'package:ballpen_shot/features/auto_track/domain/foot_region_locator.dart';
import 'package:ballpen_shot/features/auto_track/domain/golfer_box_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/gray_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_window.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_shift_estimator.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';
import 'package:ballpen_shot/features/auto_track/domain/vanished_ball.dart';
import 'package:ballpen_shot/features/auto_track/domain/vanished_ball_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/vanished_ball_input.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';

const int _side = 200;
const int _ballDiameter = 15;
const double _framesPerSecond = 30;
// 합성 구간: 타구음 2.0초, 공 이탈 프레임 60
const ImpactWindow _window = ImpactWindow(
  impactSeconds: 2,
  firstFrame: 30,
  previousEndFrame: 56,
  laterStartFrame: 64,
  lastFrame: 90,
);

/// 무늬 있는 지면 위의 밝은 공 한 장 (leftover: 공이 간 뒤 같은 자리에 남는 밝기, hasDarkSide: 공 왼쪽의 어두운 물체)
RegionFrame _frame({
  required bool hasBall,
  int leftover = 0,
  bool hasDarkSide = false,
  int ballDiameter = _ballDiameter,
}) {
  final math.Random random = math.Random(7);
  final Uint8List pixels = Uint8List(_side * _side);
  for (int y = 0; y < _side; y++) {
    for (int x = 0; x < _side; x++) {
      final double distance = math.sqrt(
        math.pow(x - 100, 2) + math.pow(y - 100, 2),
      );
      final int ground = 70 + random.nextInt(30);
      final bool isCenter = distance <= ballDiameter / 2;
      final bool isDarkObject = hasDarkSide && !isCenter && x < 100;
      pixels[y * _side + x] = isCenter
          ? (hasBall ? 220 : ground + leftover)
          : (isDarkObject ? ground ~/ 4 : ground);
    }
  }
  final GrayFrame plane = GrayFrame(
    width: _side,
    height: _side,
    pixels: pixels,
    timeSeconds: 0,
  );
  return RegionFrame(brightness: plane, blue: plane);
}

VanishedBall? _judge({
  required int? departureFrame,
  int leftover = 0,
  bool hasDarkSide = false,
  int ballDiameter = _ballDiameter,
  double? golferHeightPixels,
}) {
  const PixelRegion area = PixelRegion(
    left: 0,
    top: 0,
    width: _side,
    height: _side,
  );
  final RegionFrame before = _frame(
    hasBall: true,
    hasDarkSide: hasDarkSide,
    ballDiameter: ballDiameter,
  );
  final RegionFrame after = _frame(
    hasBall: false,
    leftover: leftover,
    ballDiameter: ballDiameter,
  );
  return VanishedBallFinder.findBest(
    VanishedBallInput(
      region: FootRegion(
        window: _window,
        area: area,
        readArea: area,
        shifts: List.filled(_window.frameCount, (x: 0.0, y: 0.0)),
        golferHeightPixels: golferHeightPixels,
      ),
      frames: <RegionFrame>[
        for (
          int frame = _window.firstFrame;
          frame <= _window.lastFrame;
          frame++
        )
          departureFrame != null && frame >= departureFrame ? after : before,
      ],
      framesPerSecond: _framesPerSecond,
    ),
  );
}

/// 오른쪽으로 도는 카메라 장면 (저해상도 100x100): 무늬 지면 + 가운데에서 위아래로 흔들리는 어두운 골퍼
/// 프레임 = 세상 무늬를 이동량만큼 민 것 (정렬하면 안쪽은 그대로, 가장자리는 화면 밖이라 끝 값 반복)
({List<GrayFrame> frames, List<PlaneShift> shifts}) _panningScene() {
  const int side = 100;
  final List<GrayFrame> frames = <GrayFrame>[];
  final List<PlaneShift> shifts = <PlaneShift>[];
  for (int index = 0; index < 10; index++) {
    final double shift = 2.0 * index;
    final Uint8List pixels = Uint8List(side * side);
    for (int y = 0; y < side; y++) {
      for (int x = 0; x < side; x++) {
        final double worldX = x - shift;
        final bool isGolfer =
            worldX >= 40 &&
            worldX < 60 &&
            y >= 30 + (index.isEven ? 0 : 6) &&
            y < 70 + (index.isEven ? 0 : 6);
        pixels[y * side + x] = isGolfer
            ? 10
            : (120 + 60 * math.sin(worldX * 0.9) + 20 * math.sin(y * 0.7))
                  .round();
      }
    }
    frames.add(
      GrayFrame(width: side, height: side, pixels: pixels, timeSeconds: 0),
    );
    shifts.add((x: shift, y: 0.0));
  }
  return (frames: frames, shifts: shifts);
}

SoundTransient _sound(double seconds, double peakRatio) => (
  timeSeconds: seconds,
  clickScore: 1,
  peakRatio: peakRatio,
  highRatio: 1,
  decayMilliseconds: 10,
);

void main() {
  testRows(
    '발밑 영역 표: 사라진 공만 타구, 남은 공·남은 대비·작은 뒤 소리는 거부',
    <String, void Function()>{
      '타구음 때 사라진 공은 위치와 이탈 프레임을 찾음': () {
        final VanishedBall ball = _judge(departureFrame: 60)!;
        expect(ball.departureFrame, 60);
        expect(ball.x, closeTo(100, 1.5));
        expect(ball.y, closeTo(100, 1.5));
      },
      '연습 스윙: 공이 남으면 타구 아님': () {
        expect(_judge(departureFrame: null), isNull);
      },
      '사라진 자리가 지면 밝기로 돌아오지 않으면 타구 아님': () {
        expect(_judge(departureFrame: 60, leftover: 60), isNull);
      },
      '밝은 점 옆의 어두운 것이 함께 비켜나면 타구 아님 (신발·바지)': () {
        expect(_judge(departureFrame: 60, hasDarkSide: true), isNull);
      },
      '먼 구도: 골퍼가 작으면(키 200px) 지름 6 공도 찾고, 골퍼를 모르면 고정 하한 9로 거부 (#228)': () {
        expect(
          _judge(
            departureFrame: 60,
            ballDiameter: 5,
            golferHeightPixels: 200,
          )?.departureFrame,
          60,
        );
        expect(_judge(departureFrame: 60, ballDiameter: 5), isNull);
      },
      '지름 하한: 골퍼 키 비례, 5~9 사이로 자름': () {
        int minimumOf(double? golferHeight) => FootRegion(
          window: _window,
          area: const PixelRegion(left: 0, top: 0, width: 1, height: 1),
          readArea: const PixelRegion(left: 0, top: 0, width: 1, height: 1),
          shifts: const <PlaneShift>[],
          golferHeightPixels: golferHeight,
        ).minimumBallDiameter;
        expect(minimumOf(null), 9);
        expect(minimumOf(1200), 9);
        expect(minimumOf(300), 7);
        expect(minimumOf(100), 5);
      },
      '영역이 읽은 화면 밖으로 밀린 프레임은 조각을 덮지 못함 (뒤 프레임 거르기)': () {
        final AlignedRegionPlane plane = AlignedRegionPlane(
          source: _frame(hasBall: false).brightness,
          originX: 0,
          originY: 0,
          shift: (x: -60.0, y: 0.0),
        );
        expect(plane.isPatchInsideSource(70, 10, 20, 20), isTrue);
        expect(plane.isPatchInsideSource(40, 10, 20, 20), isFalse);
      },
      '카메라가 돌 때 정렬로 채운 가장자리 띠보다 실제로 움직인 골퍼를 고름 (#228)': () {
        final ({List<GrayFrame> frames, List<PlaneShift> shifts}) pan =
            _panningScene();
        final GolferBox golfer = GolferBoxFinder.find(
          pan.frames,
          pan.shifts,
          isCameraFollowing: true,
        )!;
        expect(golfer.left, inInclusiveRange(30, 50));
        expect(golfer.left + golfer.width, inInclusiveRange(50, 70));
      },
      '타구 간격 안에서는 가장 큰 타구음의 구간만': () {
        final List<ImpactWindow> windows = ImpactWindow.fromSounds(
          transients: <SoundTransient>[
            _sound(15.2, 1200),
            _sound(11, 300000),
            _sound(21, 200),
          ],
          framesPerSecond: _framesPerSecond,
          totalFrameCount: 900,
        );
        expect(
          windows.map((ImpactWindow window) => window.impactSeconds),
          <double>[11, 21],
        );
      },
    },
  );
}
