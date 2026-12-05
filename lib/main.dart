import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import 'package:ballpen_shot/app/ballpen_shot_app.dart';
import 'package:ballpen_shot/core/config/app_build_flavor.dart';
import 'package:ballpen_shot/core/logging/app_error_boundary.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/presentation/analysis_method_labels.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_tools_overrides.dart';
import 'package:ballpen_shot/features/editor/data/pro_video_editor_source_video_reader.dart';
import 'package:ballpen_shot/features/field_feedback/application/field_feedback_installer.dart';
import 'package:ballpen_shot/features/library/application/shot_analysis_method_labeler.dart';
import 'package:ballpen_shot/features/library/application/shot_video_info_reader.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  installAppErrorBoundary();
  AppLogger.info('app launch', 'started');
  runApp(
    ProviderScope(
      // 개발 도구 가능 빌드(상수)에서만 상황 흉내 덮개, 현장 피드백 빌드(상수)에서만 분석 기록·전송 (#184)
      overrides: <Override>[
        // 보관함 영상 정보 읽기·분석 방식 이름 (보관함은 편집기·분석 기능을 모르므로 여기서 연결)
        shotVideoInfoReaderProvider.overrideWithValue(
          const ProVideoEditorSourceVideoReader(),
        ),
        shotAnalysisMethodLabelerProvider.overrideWithValue(
          AnalysisMethodLabels.toResultKeyLabel,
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
