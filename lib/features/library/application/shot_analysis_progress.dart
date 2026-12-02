import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 샷별 분석 진행 (샷 id > 진행): 분석 대기열을 아는 쪽이 채우고 격자 칸이 읽음
final shotAnalysisProgressProvider =
    NotifierProvider<
      ShotAnalysisProgressNotifier,
      Map<String, ShotAnalysisProgress>
    >(ShotAnalysisProgressNotifier.new);

/// 분석 대기·진행 중인 샷 하나의 진행
@immutable
class ShotAnalysisProgress {
  const ShotAnalysisProgress.waiting() : progress = null;
  const ShotAnalysisProgress.analyzing(double this.progress);

  /// 0..1, 차례를 기다리는 중이면 null
  final double? progress;

  @override
  bool operator ==(Object other) =>
      other is ShotAnalysisProgress && other.progress == progress;

  @override
  int get hashCode => progress.hashCode;
}

/// 샷별 분석 진행 보관: 대기·분석 중인 샷만 담음
class ShotAnalysisProgressNotifier
    extends Notifier<Map<String, ShotAnalysisProgress>> {
  @override
  Map<String, ShotAnalysisProgress> build() =>
      const <String, ShotAnalysisProgress>{};

  /// 전체 교체 (같으면 알리지 않음)
  void replaceAll(Map<String, ShotAnalysisProgress> progressByShotId) {
    if (mapEquals(state, progressByShotId)) return;
    state = progressByShotId;
  }
}
