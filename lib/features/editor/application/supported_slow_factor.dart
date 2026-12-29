import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/library/domain/shot_clip_edit.dart';

/// 이 기기에서 실제로 거는 느린 배속 (지원하지 않는 곳은 1)
extension SupportedSlowFactor on ShotClipEdit {
  double get supportedSlowFactor =>
      FeatureAccess.isSlowMotionSupported ? slowMotion.factor : 1;
}
