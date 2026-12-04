import 'dart:async';

import 'package:ballpen_shot/features/home/application/analysis_continuation_platform.dart';

/// 가짜 앱 밖 이어 가기: 시작 결과 방식을 시험이 정하고, 호출과 완료 알림을 기록, 네이티브 사건을 흉내
class FakeAnalysisContinuationPlatform implements AnalysisContinuationPlatform {
  FakeAnalysisContinuationPlatform({
    this.startMode = AnalysisContinuationMode.continued,
  });

  AnalysisContinuationMode startMode;
  int startCount = 0;
  int stopCount = 0;
  final List<AnalysisContinuationProgress> updates =
      <AnalysisContinuationProgress>[];
  final List<String> completionTitles = <String>[];
  final StreamController<AnalysisContinuationEvent> _eventController =
      StreamController<AnalysisContinuationEvent>.broadcast(sync: true);

  void emit(AnalysisContinuationEvent event) => _eventController.add(event);

  @override
  Stream<AnalysisContinuationEvent> get events => _eventController.stream;

  @override
  Future<AnalysisContinuationMode> start(
    AnalysisContinuationProgress progress,
  ) async {
    startCount++;
    return startMode;
  }

  @override
  Future<void> update(AnalysisContinuationProgress progress) async =>
      updates.add(progress);

  @override
  Future<void> stop() async => stopCount++;

  @override
  Future<void> showCompletion({required String title, String? detail}) async =>
      completionTitles.add(title);
}
