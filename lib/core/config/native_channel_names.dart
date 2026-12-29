/// 네이티브 채널 이름 (Dart 쪽 단일 원본)
/// 같은 이름: android MainActivity.kt·AnalysisContinuationChannel.kt·DeviceStatusChannel.kt·MemoryBudgetChannel.kt·ProcessExitChannel.kt·SharedVideoChannel.kt·VideoFrameReaderChannel.kt, ios AppDelegate.swift·AnalysisContinuationChannel.swift·HeatmapCoreMlChannel.swift·MemoryBudgetChannel.swift·ProcessExitChannel.swift·SharedVideoChannel.swift·VideoFrameReaderChannel.swift
abstract final class NativeChannelNames {
  // 앱 정보 화면 열기, '애니메이션 제거' 여부 읽기 (#751, Android)
  static const String appSettings = 'kr.suhsaechan.ballpen_shot/app_settings';
  // 앱 밖 분석 이어 가기·알림 권한·완료 알림 (#152)
  static const String analysisContinuation =
      'kr.suhsaechan.ballpen_shot/analysis_continuation';
  // 기기 상태 읽기 (#184 현장 디버깅, 테스트 빌드에서만 호출): 모델, 남은 메모리, 배터리, 발열
  static const String deviceStatus = 'kr.suhsaechan.ballpen_shot/device_status';

  /// 오디오 세션 끄기 (#1045)
  static const String audioSession = 'kr.suhsaechan.ballpen_shot/audio_session';
  // 고정 크기 CoreML 히트맵 추론 (#320, iOS 만, 테스트 빌드 가속 기본값)
  static const String heatmapCoreMl =
      'kr.suhsaechan.ballpen_shot/heatmap_core_ml';
  // 기기 메모리 예산 읽기·메모리 경고 받기 (#223): 분석 속도 값 등급 선택, 정식 빌드도 호출
  static const String memoryBudget = 'kr.suhsaechan.ballpen_shot/memory_budget';
  // App Store 코드 사용 시트 (#1052, iOS 만)
  static const String offerCode = 'kr.suhsaechan.ballpen_shot/offer_code';
  // 직전 프로세스 종료 사유 읽기 (#198 Android 11 이상, #224 iOS 앱 버전 비교): 재시도 횟수 판정에 쓰므로 정식 빌드도 호출
  static const String processExit = 'kr.suhsaechan.ballpen_shot/process_exit';
  // 다른 앱에서 공유받은 영상 가져가기 (#332)
  static const String sharedVideo = 'kr.suhsaechan.ballpen_shot/shared_video';
  // 영상 프레임 순차 읽기 (#197): 상주 디코더로 원시 화소 반환, 실패 시 앱이 썸네일 경로로 대체
  static const String videoFrameReader =
      'kr.suhsaechan.ballpen_shot/video_frame_reader';
}
