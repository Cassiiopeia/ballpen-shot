import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 분석이 앱을 벗어나도 끝까지 계속되는지: "다른 앱을 써도 계속" 문구의 조건 (#1076)
/// iOS 18 이하의 limited 는 잠깐만 이어 가 false, 값은 이어 가기 세션이 씀
final isAnalysisContinuedOutsideAppProvider =
    NotifierProvider<AnalysisOutsideAppNotifier, bool>(
      AnalysisOutsideAppNotifier.new,
    );

class AnalysisOutsideAppNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void change({required bool isContinued}) => state = isContinued;
}
