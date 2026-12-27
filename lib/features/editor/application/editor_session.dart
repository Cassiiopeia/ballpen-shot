import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auto_track/application/auto_track_result.dart';
import '../../library/domain/shot.dart';
import '../../library/domain/shot_analysis.dart';
import '../../library/domain/shot_content.dart';
import '../../trajectory/domain/ball_flight.dart';
import '../../trajectory/domain/free_line_style.dart';
import '../../trajectory/domain/trajectory_preset.dart';
import '../../trajectory/domain/trajectory_style.dart';
import 'editor_analysis_link.dart';
import 'last_analysis_outcome.dart';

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
    this.analysisLink,
    this.pendingFlights = const <BallFlight>[],
    this.hasNoAnalysisResult = false,
    this.lastAnalysisOutcome,
    this.isChoosingAnalysisRange = false,
  });

  /// 새 영상: 기본 스타일(지정한 적 없으면 첫 프리셋)과 설정의 좌우 반전으로 시작
  /// analysisResult가 있으면 다시 분석하지 않고 그 결과를 씀 (분석 대기열에서 끝난 영상)
  factory EditorSession.newVideo({
    String? sourceVideoPath,
    TrajectoryStyle? defaultStyle,
    bool isMirrored = false,
    AutoTrackResult? analysisResult,
  }) {
    final TrajectoryStyle style = defaultStyle ?? unsavedDefaultLineStyle;
    return EditorSession._(
      shotId: null,
      sourceVideoPath: sourceVideoPath,
      analysisVideoPath: sourceVideoPath,
      analysisResult: analysisResult,
      hasNoAnalysisResult:
          analysisResult != null && analysisResult.confirmedShots.isEmpty,
      lastAnalysisOutcome: LastAnalysisOutcome.fromResult(analysisResult),
      content: ShotContent(
        style: style,
        selectedPresetId: _findPresetId(style),
        isMirrored: isMirrored,
      ),
    );
  }

  /// 분석 전 구간 고르기: 분석·저장 없이 가위만 (#738)
  factory EditorSession.analysisRangeChoice(String videoPath) =>
      EditorSession._(
        shotId: null,
        sourceVideoPath: videoPath,
        analysisVideoPath: videoPath,
        content: ShotContent(style: trajectoryPresets.first.style),
        isChoosingAnalysisRange: true,
      );

  /// 저장된 샷 이어서 편집 (analysisLink가 있으면 화면 밖에서 도는 그 샷의 분석을 따라감)
  factory EditorSession.savedShot(
    Shot shot, {
    String? savedVideoPath,
    EditorAnalysisLink? analysisLink,
  }) {
    return EditorSession._(
      shotId: shot.id,
      sourceVideoPath: null,
      analysisVideoPath: savedVideoPath,
      content: shot.content,
      analysisLink: analysisLink,
      pendingFlights: shot.analysis?.pendingFlights ?? const <BallFlight>[],
      hasNoAnalysisResult: _hasNoAnalysisResult(shot),
      lastAnalysisOutcome: LastAnalysisOutcome.fromShot(shot),
    );
  }

  /// 분석 결과 없는 샷: 실패, 또는 궤적 없이 분석 기록 없음·찾은 타구 0개 (분석 대기·진행 중은 제외)
  static bool _hasNoAnalysisResult(Shot shot) {
    final ShotAnalysis? analysis = shot.analysis;
    if (analysis?.status == ShotAnalysisStatus.failed) return true;
    if (shot.content.flights.isNotEmpty) return false;
    return analysis == null ||
        (analysis.status == ShotAnalysisStatus.finished &&
            analysis.confirmedShotCount == 0);
  }

  /// 분석 전 구간 고르기 화면인지
  final bool isChoosingAnalysisRange;

  /// 저장된 샷의 id (새 영상은 null)
  final String? shotId;

  /// 새 영상의 원본 파일 경로 (저장 시 복사 대상, 웹과 저장된 샷은 null)
  final String? sourceVideoPath;

  /// 자동 감지 분석 대상 영상 (새 영상은 원본, 저장된 샷은 저장된 사본, 웹은 null)
  final String? analysisVideoPath;
  final ShotContent content;

  /// 이미 끝난 자동 감지 결과 (없으면 편집기가 열릴 때 분석)
  final AutoTrackResult? analysisResult;

  /// 화면 밖 분석 연결 (분석 대기열을 쓰지 않는 편집은 null)
  final EditorAnalysisLink? analysisLink;

  /// 저장된 샷의 적용 대기 타구 (편집기가 적용 여부를 물음)
  final List<BallFlight> pendingFlights;

  /// 분석 결과가 없거나 실패한 대상 > 편집 화면을 분석 탭으로 엶
  final bool hasNoAnalysisResult;

  /// 열 때의 지난 분석 결과 (분석 대기·진행 중이면 null)
  final LastAnalysisOutcome? lastAnalysisOutcome;

  /// 스타일이 그대로인 프리셋의 id (없으면 null)
  static String? _findPresetId(TrajectoryStyle style) {
    for (final TrajectoryPreset preset in trajectoryPresets) {
      if (preset.isSameLook(style)) return preset.id;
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
