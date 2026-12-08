import 'dart:async';
import 'dart:math' as math;

import 'package:ballpen_shot/features/auto_track/application/traced_compute.dart';

import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/domain/address_band_planner.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_builder.dart';
import 'package:ballpen_shot/features/auto_track/domain/plane_transform.dart';
import 'package:ballpen_shot/features/auto_track/domain/region_frame.dart';

/// 띠 정렬 입력: 원본 영역 묶음, 각 변환, 기준 좌표 띠
typedef _BandAlignInput = ({
  List<RgbPlane> sources,
  List<PlaneTransform> transforms,
  PixelRegion band,
});

/// 창 프레임의 1/2 정렬 띠: 묶음마다 별도 isolate 정렬 중인 결과 (창 순서)
/// 읽기는 차례로, 정렬은 최대 2묶음 동시 (원본 띠 전체를 쌓지 않음). 쓰는 쪽은 필요한 묶음만 기다려 추론과 겹침
class AlignedBandChunks {
  AlignedBandChunks._(this._chunks);

  // 동시에 정렬하는 묶음 수 (원본 영역 묶음 메모리 상한)
  static const int maximumAligningChunks = 2;
  static const int _chunkFrames = BallModelReader.colorChunkFrames;

  final List<Future<List<RgbPlane>>> _chunks;

  /// 띠 읽기 영역 원본 RGB 읽기·정렬 시작 (실패는 기다리는 쪽에 전달)
  static AlignedBandChunks start(
    BallModelReader reader,
    List<int> frames,
    List<PlaneTransform> transforms,
    PixelRegion band,
  ) {
    final List<Completer<List<RgbPlane>>> completers =
        <Completer<List<RgbPlane>>>[
          for (int start = 0; start < frames.length; start += _chunkFrames)
            Completer<List<RgbPlane>>(),
        ];
    final AlignedBandChunks chunks =
        AlignedBandChunks._(<Future<List<RgbPlane>>>[
          for (final Completer<List<RgbPlane>> completer in completers)
            completer.future,
        ]);
    reader.planColorFrames(frames);
    // 앞 묶음 실패로 기다리지 않게 되는 묶음의 실패는 버림 (기다리면 그대로 전달)
    for (final Future<List<RgbPlane>> chunk in chunks._chunks) {
      unawaited(chunk.then<void>((_) {}, onError: (Object _) {}));
    }
    unawaited(
      _feed(
        reader,
        frames,
        transforms,
        band,
        AddressBandPlanner.readAreaOf(
          band,
          transforms,
          width: reader.sourceSize.width,
          height: reader.sourceSize.height,
        ),
        completers,
      ),
    );
    return chunks;
  }

  /// 창 순번 하나의 정렬 띠
  Future<RgbPlane> halfAt(int position) async =>
      (await _chunks[position ~/ _chunkFrames])[position % _chunkFrames];

  /// 창 전체 정렬 띠 (창 순서)
  Future<List<RgbPlane>> all() async => <RgbPlane>[
    for (final List<RgbPlane> chunk in await Future.wait(_chunks)) ...chunk,
  ];

  /// 묶음 읽기 > 정렬 시작 (정렬 중 묶음이 상한이면 가장 앞 묶음 끝날 때까지 다음 읽기 대기)
  static Future<void> _feed(
    BallModelReader reader,
    List<int> frames,
    List<PlaneTransform> transforms,
    PixelRegion band,
    PixelRegion readArea,
    List<Completer<List<RgbPlane>>> completers,
  ) async {
    final List<Future<void>> aligning = <Future<void>>[];
    try {
      for (final (int index, Completer<List<RgbPlane>> completer)
          in completers.indexed) {
        final int start = index * _chunkFrames;
        final int end = math.min(start + _chunkFrames, frames.length);
        final List<RgbPlane> sources = await reader.readColorFrames(
          frames.sublist(start, end),
          readArea,
        );
        aligning.add(
          tracedCompute(_alignBand, (
            sources: sources,
            transforms: transforms.sublist(start, end),
            band: band,
          ), workName: 'bandAlign').then(
            (List<RgbPlane> halves) => _completeOnce(completer, halves),
            onError: (Object error, StackTrace stackTrace) =>
                _failOnce(completer, error, stackTrace),
          ),
        );
        if (aligning.length >= maximumAligningChunks) {
          await aligning.removeAt(0);
        }
      }
    } catch (error, stackTrace) {
      // 읽기 실패: 아직 안 끝난 묶음 모두 같은 실패
      for (final Completer<List<RgbPlane>> completer in completers) {
        _failOnce(completer, error, stackTrace);
      }
    }
  }

  // 읽기 실패로 먼저 끝난 묶음은 늦게 끝난 정렬 결과를 버림
  static void _completeOnce(
    Completer<List<RgbPlane>> completer,
    List<RgbPlane> halves,
  ) {
    if (!completer.isCompleted) completer.complete(halves);
  }

  static void _failOnce(
    Completer<List<RgbPlane>> completer,
    Object error,
    StackTrace stackTrace,
  ) {
    if (!completer.isCompleted) completer.completeError(error, stackTrace);
  }

  static List<RgbPlane> _alignBand(_BandAlignInput input) => <RgbPlane>[
    for (int index = 0; index < input.sources.length; index++)
      ModelInputBuilder.toAlignedHalfBand(
        input.sources[index],
        transform: input.transforms[index],
        bandLeft: input.band.left,
        bandTop: input.band.top,
        bandWidth: input.band.width,
        bandHeight: input.band.height,
      ),
  ];
}
