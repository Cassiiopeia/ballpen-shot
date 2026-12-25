import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// 실패 사유 분류: 파일 접근, 잘못된 데이터, 잘못된 상태, 플랫폼 호출, 시간 초과, 끝내지 못한 작업, 그 외
enum FailureReason {
  fileAccess,
  invalidData,
  invalidState,
  platformCall,
  timeout,
  // 앱이 정한 사유로 작업을 끝낼 수 없음 (예: 프레임 읽기 실패)
  incompleteOperation,
  // 분석 중 메모리가 멈춤 한도까지 돌아오지 않아 멈춤 (#471)
  lowMemory,
  unknown,
}

/// 예외 > 실패 사유 (catch-all 대신 사유를 상태·로그에 남기기 위한 단일 분류 지점)
abstract final class FailureReasonClassifier {
  // 저장 공간 부족의 POSIX 오류 번호 (ENOSPC)
  static const int noSpaceErrorNumber = 28;

  /// 저장 공간 부족인지: 파일 오류 번호, 또는 네이티브가 문구로 알린 경우
  static bool isStorageFull(Object error) {
    if (error is FileSystemException) {
      return error.osError?.errorCode == noSpaceErrorNumber;
    }
    final String description = error.toString();
    return description.contains('ENOSPC') ||
        description.contains('No space left');
  }

  static FailureReason classify(Object error) => switch (error) {
    FileSystemException() => FailureReason.fileAccess,
    FormatException() => FailureReason.invalidData,
    StateError() => FailureReason.invalidState,
    PlatformException() ||
    MissingPluginException() => FailureReason.platformCall,
    TimeoutException() => FailureReason.timeout,
    _ => FailureReason.unknown,
  };
}
