import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/library/domain/shot_video_info.dart';

/// 영상 정보 읽기 계약: 플레이어 없이 파일만으로 (못 읽으면 예외)
abstract interface class ShotVideoInfoReader {
  Future<ShotVideoInfo> readVideoInfo(String videoPath);
}

/// 샷 저장·정보 보기용 영상 정보 읽기: 영상 패키지는 편집기 data 계층만 알므로 앱 시작점(main.dart)이 연결, 기본은 없음(null = 읽지 않음)
final shotVideoInfoReaderProvider = Provider<ShotVideoInfoReader?>(
  (Ref ref) => null,
);
