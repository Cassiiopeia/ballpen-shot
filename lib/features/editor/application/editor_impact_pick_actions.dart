import 'package:ballpen_shot/features/auto_track/application/auto_track_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/impact_pick_notifier.dart';

/// 타격 순간 고르기 시작 (#313): 옵션 시트·타구·후보 선택 닫기 > 고르기 (재생 멈춤은 타임라인이 고르기 시작을 보고 함)
void startImpactPicking({
  required EditorNotifier editorNotifier,
  required AutoTrackNotifier autoTrackNotifier,
  required ImpactPickNotifier impactPickNotifier,
  ImpactPickEntry entry = ImpactPickEntry.manual,
}) {
  editorNotifier.closeOptionSheet();
  editorNotifier.selectFlight(null);
  autoTrackNotifier.selectPossible(null);
  impactPickNotifier.startPicking(entry: entry);
}

/// 여기서 분석: 고른 시각 기록 > 그 앞뒤만 분석
void analyzeAtPickedImpact({
  required Duration pickedTime,
  required AutoTrackNotifier autoTrackNotifier,
  required ImpactPickNotifier impactPickNotifier,
}) {
  impactPickNotifier.markPicked(pickedTime);
  autoTrackNotifier.startAtPickedImpact(pickedTime);
}

/// 고른 순간 분석 취소 > 다시 고르기
void cancelPickedImpactAnalysis({
  required AutoTrackNotifier autoTrackNotifier,
  required ImpactPickNotifier impactPickNotifier,
}) {
  autoTrackNotifier.cancel();
  impactPickNotifier.restartPicking();
}
