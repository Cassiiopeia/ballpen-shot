import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/ads/application/ad_coordinator.dart';
import 'package:ballpen_shot/features/editor/application/landing_guide_notifier.dart';
import 'package:ballpen_shot/features/editor/application/last_analysis_outcome.dart';
import 'package:ballpen_shot/features/editor/application/last_analysis_outcome_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/review/application/review_prompt_coordinator.dart';

/// 저장 완료 장면이 끝난 뒤 별점 요청: 완료 > 장면 움직임 + 1초 > 겹치는 것이 없으면 요청
/// 공유·본 광고·다른 창·업데이트 안내·사용법 안내·실패가 있었으면 이번은 건너뜀 (광고 안내만 건너뛴 저장은 요청)
class ExportStageReviewTrigger extends ConsumerStatefulWidget {
  const ExportStageReviewTrigger({
    super.key,
    required this.isSaved,
    required this.settleDuration,
    required this.child,
    this.isSkipped = false,
  });

  // 실패 없이 갤러리에 담은 완료 화면
  final bool isSaved;
  // 완료 장면의 움직임이 끝나기까지
  final Duration settleDuration;
  final Widget child;
  // 이번 저장은 묻지 않음
  final bool isSkipped;

  // 움직임이 끝난 뒤 완료 화면을 볼 틈
  static const Duration pauseAfterSettle = Duration(seconds: 1);

  @override
  ConsumerState<ExportStageReviewTrigger> createState() =>
      _ExportStageReviewTriggerState();
}

class _ExportStageReviewTriggerState
    extends ConsumerState<ExportStageReviewTrigger> {
  // 이 저장 화면을 연 시각 (이 뒤에 광고가 떴는지 비교)
  late final DateTime _openedAt;
  Timer? _timer;
  // 저장 화면 위에 다른 창(PRO, 권한)이 한 번이라도 올라왔는지 (광고 안내 창은 제외)
  bool _hasBeenCovered = false;

  @override
  void initState() {
    super.initState();
    _openedAt = DateTime.now();
    _schedule();
  }

  @override
  void didUpdateWidget(ExportStageReviewTrigger oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isSaved) {
      _timer?.cancel();
      _timer = null;
    } else if (!oldWidget.isSaved) {
      _schedule();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    if (!widget.isSaved) return;
    _timer?.cancel();
    _timer = Timer(
      widget.settleDuration + ExportStageReviewTrigger.pauseAfterSettle,
      _requestIfClear,
    );
  }

  void _requestIfClear() {
    if (!mounted || widget.isSkipped) return;
    if (_hasBeenCovered || _isAnythingElseShowing()) return;
    unawaited(ref.read(reviewPromptCoordinatorProvider).requestIfDue());
  }

  bool _isAnythingElseShowing() {
    final AppLifecycleState? lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return true;
    }
    if (ref.read(videoExportProvider.notifier).hasStartedShare) return true;
    final DateTime? adShownAt = ref
        .read(adCoordinatorProvider)
        .lastFullScreenAdAt;
    if (adShownAt != null && adShownAt.isAfter(_openedAt)) return true;
    if (ref.read(reviewBlockerProvider)()) return true;
    // 편집 화면에서 온 저장: 사용법 안내가 남았거나 직전 분석이 실패
    if (ref.exists(landingGuideProvider) && ref.read(landingGuideProvider)) {
      return true;
    }
    return ref.exists(lastAnalysisOutcomeProvider) &&
        ref.read(lastAnalysisOutcomeProvider)?.kind ==
            LastAnalysisOutcomeKind.failed;
  }

  @override
  Widget build(BuildContext context) {
    if (!(ModalRoute.isCurrentOf(context) ?? true) &&
        !ref.read(adCoordinatorProvider.notifier).isSaveAdIntroOpen) {
      _hasBeenCovered = true;
    }
    return widget.child;
  }
}
