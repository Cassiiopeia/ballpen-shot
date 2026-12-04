import 'dart:typed_data';

import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_runtime.dart';

/// 히트맵 추론 1회 끝날 때마다 실행의 작업 구간에 작업 1개 반영 (#166 진행률), 추론 결과는 그대로
class WorkCountingBallModelRuntime implements BallModelRuntime {
  WorkCountingBallModelRuntime(this._inner, this._run);

  final BallModelRuntime _inner;
  final AutoTrackRun _run;

  @override
  String get threadSettingLabel => _inner.threadSettingLabel;

  @override
  Future<Float32List> predictHeatmap(
    BallHeatmapModelKind kind,
    Float32List frames, {
    required int height,
    required int width,
  }) async {
    final Float32List heatmap = await _inner.predictHeatmap(
      kind,
      frames,
      height: height,
      width: width,
    );
    _run.completeWork();
    return heatmap;
  }

  @override
  Future<double> scoreImpactSound(Float32List logMel) =>
      _inner.scoreImpactSound(logMel);
}
