import 'dart:async';

import 'package:ballpen_shot/features/home/application/analysis_continuation_platform.dart';

/// 가짜 앱 밖 이어 가기: 시작 결과 방식·사유를 시험이 정하고, 호출과 알림을 기록, 네이티브 사건을 흉내
class FakeAnalysisContinuationPlatform implements AnalysisContinuationPlatform {
  FakeAnalysisContinuationPlatform({
    this.startMode = AnalysisContinuationMode.continued,
    this.startUnavailableReason,
  });

  AnalysisContinuationMode startMode;
  String? startUnavailableReason;
  int startCount = 0;
  int stopCount = 0;
  final List<AnalysisContinuationProgress> updates =
      <AnalysisContinuationProgress>[];
  final List<String> notificationTitles = <String>[];
  final StreamController<AnalysisContinuationNativeEvent> _eventController =
      StreamController<AnalysisContinuationNativeEvent>.broadcast(sync: true);

  void emit(AnalysisContinuationEvent event, {String? reason}) =>
      _eventController.add((type: event, reason: reason));

  @override
  Stream<AnalysisContinuationNativeEvent> get events => _eventController.stream;

  @override
  Future<AnalysisContinuationStartResult> start(
    AnalysisContinuationProgress progress,
  ) async {
    startCount++;
    return (mode: startMode, unavailableReason: startUnavailableReason);
  }

  @override
  Future<void> update(AnalysisContinuationProgress progress) async =>
      updates.add(progress);

  @override
  Future<void> stop() async => stopCount++;

  @override
  Future<void> showNotification({
    required String title,
    String? detail,
  }) async => notificationTitles.add(title);
}
