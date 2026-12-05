import 'dart:async';

import '../../support/table_test_runner.dart';
import 'ball_flight_tracker_rows.dart';
import 'ball_model_decision_rows.dart';
import 'heatmap_inference_planner_rows.dart';
import 'impact_sound_features_rows.dart';
import 'rest_ball_event_finder_rows.dart';

/// 학습 모델 경로(#148) 확인 표 1건: 소리 전처리·S3·비행 추적 골든, 판정·계획·실패 시 규칙 방식, 추론 상자 상한
void main() {
  testRows(
    '학습 모델 경로: Python 골든 일치, 판정 D·잔존·크롭·띠, 실패 시 규칙 방식',
    <String, FutureOr<void> Function()>{
      ...impactSoundFeatureRows(),
      ...restBallEventRows(),
      ...ballFlightTrackerRows(),
      ...ballModelDecisionRows(),
      ...heatmapInferencePlannerRows(),
    },
  );
}
