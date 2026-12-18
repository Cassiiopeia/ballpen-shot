import 'package:flutter_riverpod/flutter_riverpod.dart';

/// "준비됐어요" 알림: none 알릴 것 없음, pending 측정을 지켜봐서 완료를 알려야 함
enum TuningAnnouncement { none, pending }

/// 앱 실행 동안만 유지: 저장된 결과를 불러온 실행에서는 알리지 않음
final tuningAnnouncementProvider =
    NotifierProvider<TuningAnnouncementNotifier, TuningAnnouncement>(
      TuningAnnouncementNotifier.new,
    );

class TuningAnnouncementNotifier extends Notifier<TuningAnnouncement> {
  @override
  TuningAnnouncement build() => TuningAnnouncement.none;

  /// 측정이 도는 것을 본 때
  void markPending() => state = TuningAnnouncement.pending;

  /// 완료를 보여 준 뒤
  void markAnnounced() => state = TuningAnnouncement.none;
}
