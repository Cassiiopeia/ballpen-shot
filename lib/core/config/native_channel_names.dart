/// 네이티브 채널 이름 (Dart 쪽 단일 원본)
/// 같은 이름: android MainActivity.kt·AnalysisContinuationChannel.kt·DeviceStatusChannel.kt·ProcessExitChannel.kt·VideoFrameReaderChannel.kt, ios AppDelegate.swift·AnalysisContinuationChannel.swift·ProcessExitChannel.swift·VideoFrameReaderChannel.swift
abstract final class NativeChannelNames {
  // 앱 밖 분석 이어 가기·알림 권한·완료 알림 (#152)
  static const String analysisContinuation =
      'kr.suhsaechan.ballpen_shot/analysis_continuation';
  // 기기 상태 읽기 (#184 현장 디버깅, 테스트 빌드에서만 호출): 모델, 남은 메모리, 배터리, 발열
  static const String deviceStatus = 'kr.suhsaechan.ballpen_shot/device_status';
  // 직전 프로세스 종료 사유 읽기 (#198 Android 11 이상, #224 iOS 앱 버전 비교): 재시도 횟수 판정에 쓰므로 정식 빌드도 호출
  static const String processExit = 'kr.suhsaechan.ballpen_shot/process_exit';
  // 영상 프레임 순차 읽기 (#197): 상주 디코더로 원시 화소 반환, 실패 시 앱이 썸네일 경로로 대체
  static const String videoFrameReader =
      'kr.suhsaechan.ballpen_shot/video_frame_reader';
}
