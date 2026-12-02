import 'package:flutter/foundation.dart';

import '../../library/domain/shot_content.dart';
import '../../trajectory/domain/trajectory_curve.dart';
import '../../trajectory/domain/trajectory_point.dart';
import '../../trajectory/domain/trajectory_style.dart';

/// 편집 도구: 오른쪽 도구 줄 순서와 동일
enum EditorTool { preset, color, line, effect, video }

/// 편집 화면 상태: 궤적 점, 스타일, 선택 도구, 재생 옵션
@immutable
class EditorState {
  EditorState({
    this.points = const [],
    this.style = TrajectoryStyle.fallback,
    this.selectedPresetId,
    this.selectedTool = EditorTool.preset,
    this.selectedPointIndex,
    this.isMirrored = false,
    this.isFullPathVisible = false,
    this.playbackSpeed = 1.0,
    this.canUndo = false,
    this.canRedo = false,
    ShotContent? savedContent,
    TrajectoryCurve? curve,
  }) : savedContent =
           savedContent ??
           ShotContent(
             points: points,
             style: style,
             selectedPresetId: selectedPresetId,
             isMirrored: isMirrored,
           ),
       curve = curve ?? TrajectoryCurve.fromPoints(points);

  /// 시간순 정렬 유지
  final List<TrajectoryPoint> points;
  final TrajectoryStyle style;

  /// 스타일을 직접 바꾸면 null
  final String? selectedPresetId;

  /// null이면 옵션 띠 닫힘
  final EditorTool? selectedTool;
  final int? selectedPointIndex;
  final bool isMirrored;
  final bool isFullPathVisible;

  /// 재생 배속: 0.25, 0.5, 1.0
  final double playbackSpeed;
  final bool canUndo;
  final bool canRedo;

  /// 편집 시작 시점의 내용 (변경 여부 비교 기준)
  final ShotContent savedContent;

  /// points가 바뀔 때만 새로 계산
  final TrajectoryCurve curve;

  /// 지금 저장하면 기록될 내용
  ShotContent get currentContent => ShotContent(
    points: points,
    style: style,
    selectedPresetId: selectedPresetId,
    isMirrored: isMirrored,
  );

  /// 편집 시작 이후 점·스타일·좌우 반전이 바뀌었는지
  bool get hasUnsavedChanges => !currentContent.hasSameEditAs(savedContent);

  EditorState copyWith({
    List<TrajectoryPoint>? points,
    TrajectoryStyle? style,
    String? Function()? selectedPresetId,
    EditorTool? Function()? selectedTool,
    int? Function()? selectedPointIndex,
    bool? isMirrored,
    bool? isFullPathVisible,
    double? playbackSpeed,
    bool? canUndo,
    bool? canRedo,
  }) {
    return EditorState(
      points: points ?? this.points,
      style: style ?? this.style,
      selectedPresetId: selectedPresetId != null
          ? selectedPresetId()
          : this.selectedPresetId,
      selectedTool: selectedTool != null ? selectedTool() : this.selectedTool,
      selectedPointIndex: selectedPointIndex != null
          ? selectedPointIndex()
          : this.selectedPointIndex,
      isMirrored: isMirrored ?? this.isMirrored,
      isFullPathVisible: isFullPathVisible ?? this.isFullPathVisible,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      canUndo: canUndo ?? this.canUndo,
      canRedo: canRedo ?? this.canRedo,
      savedContent: savedContent,
      curve: points == null ? curve : null,
    );
  }
}
