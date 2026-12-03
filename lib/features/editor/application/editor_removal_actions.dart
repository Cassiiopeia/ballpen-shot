import 'package:ballpen_shot/core/format/korean_object_particle.dart';
import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/editor/application/flight_numbering.dart';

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
void removePointWithNotice({
  required EditorNotifier editorNotifier,
  required EditorNoticeNotifier noticeNotifier,
  required int pointIndex,
}) {
  final int pointNumber = pointIndex + 1;
  editorNotifier.removePoint(pointIndex);
  noticeNotifier.showRemoved(
    '점 $pointNumber${KoreanObjectParticle.afterNumber(pointNumber)} 삭제했어요',
  );
}
