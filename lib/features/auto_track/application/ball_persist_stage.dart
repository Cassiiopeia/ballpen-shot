import 'package:ballpen_shot/features/auto_track/application/address_model_stage.dart';
import 'package:ballpen_shot/features/auto_track/application/address_window_preparer.dart';
import 'package:ballpen_shot/features/auto_track/application/ball_model_reader.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/model_input_change_gate.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_event_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/rest_ball_persistence.dart';

/// 빠르게 잔존 확인 (원본: m5_fast_persist, R 필수 조건): 이탈 뒤 [이탈+1, 이탈+확인 길이+10] 만 지면 보정 > 이탈 자리 크롭 히트맵
/// > 정지 공(소리 모드 τ_rest) > (이탈, 이탈+확인 길이] 에 시작한 정지 공이 30px 안이면 남은 공. 구간을 못 읽으면 사라진 공
/// 확인 길이: 빠르게 2초 (직접 설정에서 20초 가능)
/// 타구음 후보 창 밖 프레임은 변화 감지 게이트 (#166)
abstract final class BallPersistStage {
  static Future<bool> isBallRemaining(
    BallModelReader reader,
    BallModelRuntime runtime, {
    required int departureFrame,
    required ({double x, double y}) spot,
    required List<double> soundSeconds,
    required double persistSeconds,
  }) async {
    final double framesPerSecond = reader.videoInfo.framesPerSecond;
    final int first = departureFrame + 1;
    final int last =
        departureFrame +
        (persistSeconds * framesPerSecond).round() +
        RestBallEventFinder.restFrames;
    final List<int> frames = <int>[
      for (
        int frame = first;
        frame <= last && frame <= reader.lastFrame;
        frame++
      )
        frame,
    ];
    final AddressWindowPlan? plan = await AddressWindowPreparer(
      reader,
    ).takeFrames(0, frames, (first: first, last: last));
    if (plan == null) return false;
    const int scale = BallModelSettings.addressDownscale;
    final AddressCropHeatmaps crop = await AddressModelStage.inferSpotHeatmaps(
      reader,
      runtime,
      frames: plan.frames,
      transforms: plan.transforms,
      spot: spot,
      coreHalfModelPixels: BallModelSettings.persistCropCoreHalfModelPixels,
      isReuseAllowedAt: (int position) =>
          ModelInputChangeGate.isReuseAllowedFrame(
            plan.frames[position],
            soundSeconds,
            framesPerSecond,
          ),
    );
    return RestBallPersistence.isRestBallRemaining(
      departureFrame: departureFrame,
      x: spot.x,
      y: spot.y,
      rests: <RestBallSpot>[
        for (final RestTrack track in RestBallEventFinder.findRestTracks(
          crop.heatmaps,
          BallModelSettings.restThreshold,
          scale,
        ))
          (
            x: crop.originX + track.x * scale,
            y: crop.originY + track.y * scale,
            startFrame: plan.frames[track.startIndex],
          ),
      ],
      framesPerSecond: framesPerSecond,
      persistSeconds: persistSeconds,
    );
  }
}
