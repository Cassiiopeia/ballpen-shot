import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auto_track/application/auto_track_result.dart';
import '../../library/domain/shot.dart';
import '../../library/domain/shot_content.dart';
import '../../trajectory/domain/trajectory_preset.dart';
import '../../trajectory/domain/trajectory_style.dart';

/// 지금 편집하는 대상. 편집 화면을 열기 전에 open으로 지정
final editorSessionProvider =
    NotifierProvider<EditorSessionNotifier, EditorSession>(
      EditorSessionNotifier.new,
    );

/// 편집 대상: 새 영상 또는 저장된 샷, 시작할 때의 편집 내용
@immutable
class EditorSession {
  const EditorSession._({
    required this.shotId,
    required this.sourceVideoPath,
    required this.analysisVideoPath,
    required this.content,
    this.analysisResult,
  });

  /// 새 영상: 기본 스타일로 시작 (지정한 적 없으면 첫 프리셋)
  /// analysisResult가 있으면 다시 분석하지 않고 그 결과를 씀 (분석 대기열에서 끝난 영상)
  factory EditorSession.newVideo({
    String? sourceVideoPath,
    TrajectoryStyle? defaultStyle,
    AutoTrackResult? analysisResult,
  }) {
    final TrajectoryStyle style = defaultStyle ?? trajectoryPresets.first.style;
    return EditorSession._(
      shotId: null,
      sourceVideoPath: sourceVideoPath,
      analysisVideoPath: sourceVideoPath,
      analysisResult: analysisResult,
      content: ShotContent(
        style: style,
        selectedPresetId: _findPresetId(style),
      ),
    );
  }

  /// 저장된 샷 이어서 편집
  factory EditorSession.savedShot(Shot shot, {String? savedVideoPath}) {
    return EditorSession._(
      shotId: shot.id,
      sourceVideoPath: null,
      analysisVideoPath: savedVideoPath,
      content: shot.content,
    );
  }

  /// 저장된 샷의 id (새 영상은 null)
  final String? shotId;

  /// 새 영상의 원본 파일 경로 (저장 시 복사 대상, 웹과 저장된 샷은 null)
  final String? sourceVideoPath;

  /// 자동 감지 분석 대상 영상 (새 영상은 원본, 저장된 샷은 저장된 사본, 웹은 null)
  final String? analysisVideoPath;
  final ShotContent content;

  /// 이미 끝난 자동 감지 결과 (없으면 편집기가 열릴 때 분석)
  final AutoTrackResult? analysisResult;

  /// 스타일이 그대로인 프리셋의 id (없으면 null)
  static String? _findPresetId(TrajectoryStyle style) {
    for (final TrajectoryPreset preset in trajectoryPresets) {
      if (preset.style == style) return preset.id;
    }
    return null;
  }
}

/// 편집 대상 지정
class EditorSessionNotifier extends Notifier<EditorSession> {
  @override
  EditorSession build() => EditorSession.newVideo();

  void open(EditorSession session) {
    state = session;
  }
}
