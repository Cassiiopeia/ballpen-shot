/// 네이티브 채널 이름 (Dart 쪽 단일 원본)
/// 같은 이름: android MainActivity.kt·AnalysisContinuationChannel.kt, ios AppDelegate.swift·AnalysisContinuationChannel.swift
abstract final class NativeChannelNames {
  // 앱 밖 분석 이어 가기·알림 권한·완료 알림 (#152)
  static const String analysisContinuation =
      'kr.suhsaechan.ballpen_shot/analysis_continuation';
}
