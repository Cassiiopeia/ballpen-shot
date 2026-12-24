import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/trajectory/domain/free_line_style.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 새 영상에 쓰는 선: 저장한 기본 선 (무료는 투어 + 저장한 색, 저장값은 그대로 두어 구매하면 돌아옴)
final newVideoStyleProvider = Provider<TrajectoryStyle>((Ref ref) {
  final TrajectoryStyle saved =
      ref.watch(shotLibraryProvider).value?.defaultStyle ??
      trajectoryPresets.first.style;
  return ref.watch(featureAccessProvider).hasAllLineStyles
      ? saved
      : toFreeLineStyle(saved);
});
