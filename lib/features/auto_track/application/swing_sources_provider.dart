import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/memory_budget_controller.dart';
import 'package:ballpen_shot/features/auto_track/data/native_sequential_frame_reader.dart';
import 'package:ballpen_shot/features/auto_track/data/pro_video_editor_swing_source.dart';
import 'package:ballpen_shot/features/auto_track/data/sequential_decoder_swing_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_frame_source.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_video_file_source.dart';

/// 영상 파일 하나의 프레임·오디오 소스
typedef SwingSources = ({
  SwingFrameSource frameSource,
  SwingAudioSource audioSource,
});

/// 순차 디코더 채널이 있는 플랫폼 (#197): android, ios (그 외는 썸네일 경로만)
bool get hasSequentialFrameDecoder =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// 기본 소스: 영상 파일 하나를 프레임·오디오 모두 읽는 소스 (현장 디버깅 덮개도 같은 구성)
/// 프레임은 순차 디코더로 읽고, 실패하면 썸네일 경로로 대체 (#197)
SwingSources createDefaultSwingSources(String videoPath) {
  final ProVideoEditorSwingSource thumbnailSource = ProVideoEditorSwingSource(
    videoPath,
  );
  final SwingVideoFileSource source = hasSequentialFrameDecoder
      ? SequentialDecoderSwingSource(
          thumbnailSource: thumbnailSource,
          frameReader: NativeSequentialFrameReader(videoPath),
          // 묶음·캐시·디코더 세션 상한 = 기기 메모리 예산 등급 (#223)
          readMemoryBudgetSettings: () =>
              MemoryBudgetController.shared.currentSettings,
        )
      : thumbnailSource;
  return (frameSource: source, audioSource: source);
}

/// 영상 경로 > 소스 (시험은 가짜 소스, 현장 피드백 빌드는 분석 시작 기록 덮개로 교체)
final swingSourcesFactoryProvider =
    Provider<SwingSources Function(String videoPath)>(
      (Ref ref) => createDefaultSwingSources,
    );
