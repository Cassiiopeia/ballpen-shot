import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';

final videoExportDefaultsProvider =
    NotifierProvider<VideoExportDefaultsNotifier, VideoExportOptions>(
      VideoExportDefaultsNotifier.new,
    );

/// 영상 저장 옵션의 시작 값 (설정 화면): 해상도, 궤적 포함·표시 방식, 배속. 저장값 불러오기, 바꾸면 바로 저장
/// 저장 시트에서 바꾼 값은 이번 실행에만 (여기에는 남지 않음)
class VideoExportDefaultsNotifier extends Notifier<VideoExportOptions> {
  // preferences.json: ExportResolution 이름
  static const String resolutionPreferenceKey = 'exportResolution';
  // preferences.json: 저장 영상에 궤적을 넣는지
  static const String trajectoryIncludedPreferenceKey =
      'isExportTrajectoryIncluded';
  // preferences.json: ExportTrajectoryDisplay 이름
  static const String trajectoryDisplayPreferenceKey =
      'exportTrajectoryDisplay';
  // preferences.json: ExportPlaybackSpeed 이름
  static const String playbackSpeedPreferenceKey = 'exportPlaybackSpeed';

  static const String _logTag = 'video export defaults';

  // 불러오기 전에 사용자가 바꾼 값은 저장값으로 덮지 않음
  bool _hasUserChanged = false;

  @override
  VideoExportOptions build() {
    _loadSavedPreference();
    return const VideoExportOptions();
  }

  Future<void> _loadSavedPreference() async {
    try {
      final AppPreferenceStore store = ref.read(appPreferenceStoreProvider);
      final String? resolutionName = await store.readString(
        resolutionPreferenceKey,
      );
      final bool? isTrajectoryIncluded = await store.readBool(
        trajectoryIncludedPreferenceKey,
      );
      final String? displayName = await store.readString(
        trajectoryDisplayPreferenceKey,
      );
      final String? speedName = await store.readString(
        playbackSpeedPreferenceKey,
      );
      if (_hasUserChanged || !ref.mounted) return;
      // 저장값이 없거나 모르는 이름이면 지금 값 유지
      state = state.copyWith(
        resolution: ExportResolution.values.asNameMap()[resolutionName],
        isTrajectoryIncluded: isTrajectoryIncluded,
        trajectoryDisplay: ExportTrajectoryDisplay.values
            .asNameMap()[displayName],
        playbackSpeed: ExportPlaybackSpeed.values.asNameMap()[speedName],
      );
    } catch (error) {
      _logFailure('load', FailureReasonClassifier.classify(error), error);
    }
  }

  /// 값 변경: 화면 먼저 반영 > 저장 (저장 실패는 기록만)
  Future<void> change(
    VideoExportOptions Function(VideoExportOptions current) apply,
  ) async {
    _hasUserChanged = true;
    final VideoExportOptions options = apply(state);
    state = options;
    try {
      final AppPreferenceStore store = ref.read(appPreferenceStoreProvider);
      await store.writeString(resolutionPreferenceKey, options.resolution.name);
      await store.writeBool(
        trajectoryIncludedPreferenceKey,
        isEnabled: options.isTrajectoryIncluded,
      );
      await store.writeString(
        trajectoryDisplayPreferenceKey,
        options.trajectoryDisplay.name,
      );
      await store.writeString(
        playbackSpeedPreferenceKey,
        options.playbackSpeed.name,
      );
    } catch (error) {
      _logFailure('save', FailureReasonClassifier.classify(error), error);
    }
  }

  void _logFailure(String action, FailureReason reason, Object error) =>
      AppLogger.warning(
        _logTag,
        '$action failed : reason=${reason.name}',
        error: error,
      );
}
