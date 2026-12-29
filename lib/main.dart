import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:ballpen_shot/features/app_update/application/app_update_controller.dart';
import 'package:ballpen_shot/features/review/application/review_prompt_coordinator.dart';
import 'package:ballpen_shot/app/ballpen_shot_app.dart';
import 'package:ballpen_shot/core/config/app_build_flavor.dart';
import 'package:ballpen_shot/core/logging/app_error_boundary.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/memory_budget_controller.dart';
import 'package:ballpen_shot/features/auto_track/domain/align_kernels.dart';
import 'package:ballpen_shot/features/auto_track/presentation/analysis_method_labels.dart';
import 'package:ballpen_shot/core/failure/interrupted_previous_run_callback.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_tools_overrides.dart';
import 'package:ballpen_shot/features/editor/data/pro_video_editor_source_video_reader.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_installer.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_method_labeler.dart';
import 'package:ballpen_shot/features/library/application/shot_video_info_reader.dart';
import 'package:ballpen_shot/features/video_import/application/temporary_video_copies.dart';

// 디코드한 그림 캐시 상한 (40MB, 기본 100MB): 3배 밀도 보관함 미리보기 약 80장 (#777)
const int _decodedImageCacheMaximumBytes = 40 << 20;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  PaintingBinding.instance.imageCache.maximumSizeBytes =
      _decodedImageCacheMaximumBytes;
  installAppErrorBoundary();
  AppLogger.info('app launch', 'started');
  // 화면 정렬 계산 경로 (#509)
  AppLogger.info('align kernels', AlignKernels.isUsable ? 'native' : 'dart');
  // 메모리 경고 받기 (#223): 분석 중이면 즉시 속도 값 등급 한 단계 낮춤, 분석 밖이면 다음 분석 시작 등급에 반영
  MemoryBudgetController.shared.startListeningMemoryWarnings();
  // 지난 실행이 남긴 임시 영상 사본 정리 (화면·분석을 기다리게 하지 않음)
  unawaited(const TemporaryVideoCopies().deleteLeftovers(now: DateTime.now()));
  runApp(
    ProviderScope(
      // 개발 도구 가능 빌드(상수)에서만 상황 흉내 덮개, 현장 피드백 빌드(상수)에서만 분석 기록·전송 (#184)
      overrides: <Override>[
        // 새 버전 안내가 떠 있으면 별점 요청을 미룸
        reviewBlockerProvider.overrideWith(
          (Ref ref) => () {
            final AppUpdateState? update = ref.read(appUpdateProvider);
            return update != null && !update.isHidden;
          },
        ),
        // 보관함 영상 정보 읽기·분석 방식 이름 (보관함은 편집기·분석 기능을 모르므로 여기서 연결)
        shotVideoInfoReaderProvider.overrideWithValue(
          const ProVideoEditorSourceVideoReader(),
        ),
        shotAnalysisMethodLabelerProvider.overrideWithValue(
          AnalysisMethodLabels.toResultKeyLabel,
        ),
        // 직전 실행이 분석 중 꺼졌으면 이 실행의 분석을 한 단계 낮춰 시작 (#496)
        interruptedPreviousRunCallbackProvider.overrideWithValue(
          MemoryBudgetController.shared.noteInterruptedPreviousRun,
        ),
        if (AppBuildFlavor.canUseDevTools) ...buildDevToolsOverrides(),
        if (AppBuildFlavor.canSendFieldFeedback)
          ...installFieldFeedback((
            serverUrl: AppBuildFlavor.fieldFeedbackUrl,
            token: AppBuildFlavor.fieldFeedbackToken,
            commitSha: AppBuildFlavor.commitSha,
            flavorName: AppBuildFlavor.buildKindName,
          )),
      ],
      child: const BallpenShotApp(),
    ),
  );
}
