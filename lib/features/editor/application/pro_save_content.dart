import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/editor/application/supported_slow_factor.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/library/domain/shot_clip_edit.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_scorecard.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/free_line_style.dart';

/// 저장 결과에 들어가는 PRO 항목 (저장 전 안내 창의 한 줄)
enum ProSaveItem { line, bounce, slowMotion, halfSpeed, fullPath, scorecard }

/// 저장·공유의 판단 한 곳: 지금 등급으로 저장할 수 없는 항목 (PRO 면 빈 집합)
/// 원본 영상 저장은 그림이 없어 선·튐·스코어 표시는 세지 않음 (배속·슬로모션은 적용됨)
Set<ProSaveItem> findProSaveItems(
  ShotContent content,
  VideoExportOptions options,
  FeatureAccess access,
) => <ProSaveItem>{
  if (!access.hasAllExportChoices &&
      options.playbackSpeed != options.toFreeChoices().playbackSpeed)
    ProSaveItem.halfSpeed,
  if (!access.hasAllExportChoices &&
      options.isTrajectoryIncluded &&
      options.trajectoryDisplay != options.toFreeChoices().trajectoryDisplay)
    ProSaveItem.fullPath,
  if (options.isTrajectoryIncluded &&
      !access.hasAllLineStyles &&
      content.style != toFreeLineStyle(content.style))
    ProSaveItem.line,
  if (options.isTrajectoryIncluded &&
      !access.hasAllLineStyles &&
      content.flights.any(
        (BallFlight flight) => flight.bounceRestOffset != null,
      ))
    ProSaveItem.bounce,
  if (!access.canUseSlowMotion && content.clipEdit.supportedSlowFactor != 1)
    ProSaveItem.slowMotion,
  if (options.isTrajectoryIncluded &&
      !access.hasAllScorecardStyles &&
      content.overlay.scorecard.hasContent &&
      content.overlay.scorecard.style != ScorecardStyle.values.first)
    ProSaveItem.scorecard,
};

/// 저장에 쓰는 옵션: 지금 등급에서 잠긴 배속·표시만 무료 값으로
VideoExportOptions toSavableOptions(
  VideoExportOptions options,
  FeatureAccess access,
) => access.hasAllExportChoices ? options : options.toFreeChoices();

/// 저장에 쓰는 내용: 지금 등급에서 잠긴 값만 무료 값으로 (편집 내용·보관함 값은 그대로)
ShotContent toSavableContent(ShotContent content, FeatureAccess access) {
  // 옵션과 무관한 항목만 필요
  final Set<ProSaveItem> lockedItems = findProSaveItems(
    content,
    const VideoExportOptions(),
    access,
  );
  if (lockedItems.isEmpty) return content;
  return content.copyWith(
    style: lockedItems.contains(ProSaveItem.line)
        ? toFreeLineStyle(content.style)
        : null,
    flights: lockedItems.contains(ProSaveItem.bounce)
        ? <BallFlight>[
            for (final BallFlight flight in content.flights)
              flight.withBounce(null),
          ]
        : null,
    clipEdit: lockedItems.contains(ProSaveItem.slowMotion)
        ? content.clipEdit.copyWith(slowMotion: ShotSlowMotion.off)
        : null,
    overlay: lockedItems.contains(ProSaveItem.scorecard)
        ? content.overlay.copyWith(
            scorecard: content.overlay.scorecard.copyWith(
              style: ScorecardStyle.values.first,
            ),
          )
        : null,
  );
}
