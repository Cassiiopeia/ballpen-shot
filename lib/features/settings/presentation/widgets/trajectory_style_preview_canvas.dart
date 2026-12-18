import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/application/shot_library_notifier.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_activity.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';

/// 지금 기본 스타일 (지정한 적 없으면 새 영상이 쓰는 첫 프리셋)
final defaultTrajectoryStyleProvider = Provider<TrajectoryStyle>(
  (Ref ref) =>
      ref.watch(shotLibraryProvider).value?.defaultStyle ??
      trajectoryPresets.first.style,
);

/// 기본 선 미리보기: 골프장 장면 그림 위에 편집 화면과 같은 그리기·굵기
class TrajectoryStylePreviewCanvas extends ConsumerWidget {
  const TrajectoryStylePreviewCanvas({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(BsRadius.inner),
        child: AspectRatio(
          aspectRatio: TrajectoryCourse.aspectRatio,
          child: TrajectoryCourse(
            style: ref.watch(defaultTrajectoryStyleProvider),
          ),
        ),
      ),
    );
  }
}
