import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_result.dart';
import 'package:ballpen_shot/features/editor/application/auto_track_flight_mapper.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';

/// 선택한 후보로 궤적 만들기: 타구 추가(되돌리기 1회) > 후보 목록에서 제거
void createFlightFromPossible({
  required EditorNotifier editorNotifier,
  required AutoTrackNotifier autoTrackNotifier,
  required AutoTrackCandidate? possible,
}) {
  if (possible == null) return;
  editorNotifier.addFlights(<BallFlight>[
    AutoTrackFlightMapper.toFlight(possible),
  ]);
  autoTrackNotifier.removeSelectedPossible();
}
