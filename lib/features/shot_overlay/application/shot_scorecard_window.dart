import 'package:ballpen_shot/features/shot_overlay/application/overlay_fade_window.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';

/// 스코어 표시가 보이는 구간
abstract final class ShotScorecardWindow {
  /// 보여 줄 칸이 없으면 null
  static OverlayFadeWindow? of(
    ShotScorecard scorecard, {
    bool isFadeEnabled = true,
  }) => scorecard.hasContent
      ? OverlayFadeWindow(
          start: scorecard.visibleFrom,
          end: scorecard.visibleUntil,
          isFadeEnabled: isFadeEnabled,
        )
      : null;
}
