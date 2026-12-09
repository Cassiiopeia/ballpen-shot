import 'package:ballpen_shot/core/format/korean_object_particle.dart';
import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/flight_numbering.dart';
import 'package:ballpen_shot/features/editor/application/point_navigation.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_prediction_removal.dart';

/// 선택한 타구 삭제: 확인 없이 삭제(되돌리기 1회) > "타구 2를 삭제했어요 · 되돌리기" 알림
void removeSelectedFlightWithNotice({
  required EditorNotifier editorNotifier,
  required EditorNoticeNotifier noticeNotifier,
  required EditorState editorState,
}) {
  final int? flightIndex = editorState.selectedFlightIndex;
  if (flightIndex == null) return;
  final int? flightNumber = FlightNumbering.numberOf(
    editorState.flights,
    flightIndex,
  );
  editorNotifier.removeSelectedFlight();
  noticeNotifier.showRemoved(
    flightNumber == null
        ? '타구를 삭제했어요'
        : '${FlightNumbering.toName(flightNumber)}'
              '${KoreanObjectParticle.afterNumber(flightNumber)} 삭제했어요',
  );
}

/// 선택한 타구의 점 삭제: 삭제(되돌리기 1회) > "점 3을 삭제했어요 · 되돌리기" 알림
/// 예측 점이면 예측 구간 전체 > "착지 예측을 삭제했어요" (#371)
void removePointWithNotice({
  required EditorNotifier editorNotifier,
  required EditorNoticeNotifier noticeNotifier,
  required EditorState editorState,
  required int pointIndex,
}) {
  final BallFlight? flight = editorState.selectedFlight;
  if (flight == null || pointIndex >= flight.points.length) return;
  // 점 줄의 번호와 같은 번호 (손잡이 있는 점 순서)
  final int pointNumber =
      PointNavigation.toHandleIndexes(flight).indexOf(pointIndex) + 1;
  final bool isPrediction = TrajectoryPredictionRemoval.isPredictionPoint(
    flight,
    pointIndex,
  );
  editorNotifier.removePoint(pointIndex);
  noticeNotifier.showRemoved(
    isPrediction
        ? '착지 예측을 삭제했어요'
        : '점 $pointNumber'
              '${KoreanObjectParticle.afterNumber(pointNumber)} 삭제했어요',
  );
}

/// 선택한 타구를 자동 결과로 복원: 복원(되돌리기 1회) > "자동 결과로 복원했어요 · 되돌리기" 알림
void restoreSelectedFlightToAutoWithNotice({
  required EditorNotifier editorNotifier,
  required EditorNoticeNotifier noticeNotifier,
}) {
  editorNotifier.restoreSelectedFlightToAuto();
  noticeNotifier.showRemoved('자동 결과로 복원했어요');
}
