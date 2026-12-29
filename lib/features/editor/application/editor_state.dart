import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../library/domain/shot_clip_edit.dart';
import '../../library/domain/shot_content.dart';
import '../../library/domain/shot_frame.dart';
import '../../library/domain/shot_trim_range.dart';
import '../../shot_overlay/domain/shot_overlay.dart';
import '../../trajectory/domain/ball_flight.dart';
import '../../trajectory/domain/trajectory_curve.dart';
import '../../trajectory/domain/trajectory_point.dart';
import '../../trajectory/domain/trajectory_style.dart';
import 'trajectory_point_editing.dart';

/// 편집 탭: 영상 아래 탭 줄 순서와 동일
/// analysis 분석 방식·자동 분석, preset 프리셋과 선(두께·꼬리·선 끝), color 색, effect 효과, record 기록(타깃·타석) (영상 저장은 위 줄)
enum EditorTab { analysis, preset, color, effect, record }

/// 편집 화면 상태: 타구별 궤적과 선택한 타구, 스타일, 부가 요소(표식), 선택 탭, 재생 옵션
/// 점 추가·이동·삭제는 선택한 타구에 적용, 스타일·부가 요소는 모든 타구가 공유
@immutable
class EditorState {
  EditorState({
    List<BallFlight> flights = const <BallFlight>[],
    this.selectedFlightIndex,
    this.style = TrajectoryStyle.fallback,
    this.selectedPresetId,
    this.overlay = ShotOverlay.none,
    this.trim,
    this.isTrimAuto = false,
    this.clipEdit = ShotClipEdit.none,
    this.selectedTab = EditorTab.preset,
    this.isOptionSheetOpen = false,
    this.selectedPointIndex,
    this.isPointRemoveBadgeShown = false,
    this.isMirrored = false,
    this.isFullPathVisible = false,
    this.isTrajectoryVisible = true,
    this.playbackSpeed = 1.0,
    this.canUndo = false,
    this.canRedo = false,
    ShotContent? savedContent,
  }) : flights = List<BallFlight>.unmodifiable(flights),
       savedContent =
           savedContent ??
           ShotContent(
             flights: _withoutEmptyFlights(flights),
             style: style,
             selectedPresetId: selectedPresetId,
             isMirrored: isMirrored,
             overlay: overlay,
             trim: trim,
             isTrimAuto: isTrimAuto,
             clipEdit: clipEdit,
           );

  static final BallFlight _noFlight = BallFlight();

  /// 임팩트 시각 순서 (직접 추가한 빈 타구는 맨 뒤)
  final List<BallFlight> flights;

  /// 점을 찍고 고치는 대상 타구 (타구가 없으면 null)
  final int? selectedFlightIndex;
  final TrajectoryStyle style;

  /// 스타일을 직접 바꾸면 null
  final String? selectedPresetId;

  /// 영상 위 부가 요소 (표식 설정, 프리셋·기본 스타일과 별개)
  final ShotOverlay overlay;

  /// 남길 구간 (null: 영상 전체)
  final ShotTrimRange? trim;

  /// 자를 구간을 자동으로 정한 상태 (고른 타구를 바꾸면 따라감)
  final bool isTrimAuto;

  /// 영상 자체 편집 (소리 끄기)
  final ShotClipEdit clipEdit;

  final EditorTab selectedTab;

  /// 선택 탭의 옵션 시트 열림 (열리면 그만큼 영상 영역이 줄어듦)
  final bool isOptionSheetOpen;

  /// 선택한 타구 안의 점 위치
  final int? selectedPointIndex;

  /// 선택한 점 위 삭제(X) 표시 (길게 누른 점, #371)
  final bool isPointRemoveBadgeShown;
  final bool isMirrored;
  final bool isFullPathVisible;

  /// 편집 화면 궤적 표시 (false: 선·손잡이를 잠시 숨겨 공 위치 확인, 저장·영상 저장에는 영향 없음)
  final bool isTrajectoryVisible;

  /// 재생 배속: 0.25, 0.5, 1.0
  final double playbackSpeed;
  final bool canUndo;
  final bool canRedo;

  /// 편집 시작 시점의 내용 (변경 여부 비교 기준)
  final ShotContent savedContent;

  /// 저장에 남는 영상 영역 (보이는 방향 0..1)
  ShotFrameArea frameFor(double videoAspectRatio) => ShotFrame.of(
    flights: flights,
    aspectRatio: clipEdit.aspectRatio,
    chosenCenter: clipEdit.frameCenter,
    videoAspectRatio: videoAspectRatio,
    isMirrored: isMirrored,
  );

  /// 선택한 타구 (없으면 null)
  BallFlight? get selectedFlight {
    final int? flightIndex = selectedFlightIndex;
    return flightIndex != null && flightIndex < flights.length
        ? flights[flightIndex]
        : null;
  }

  /// 타깃 자리·거리를 고치는 타구: 선택한 타구, 없거나 착지 점이 없으면 착지 점 있는 첫 타구 (없으면 null)
  int? get targetFlightIndex {
    final int? flightIndex = selectedFlightIndex;
    if (flightIndex != null && selectedFlight?.landingIndex != null) {
      return flightIndex;
    }
    final int firstIndex = flights.indexWhere(
      (BallFlight flight) => flight.landingIndex != null,
    );
    return firstIndex < 0 ? null : firstIndex;
  }

  /// 선택한 타구의 점 (시간순, 타구가 없으면 빈 목록)
  List<TrajectoryPoint> get points => (selectedFlight ?? _noFlight).points;

  /// 선택한 타구의 곡선
  TrajectoryCurve get curve => (selectedFlight ?? _noFlight).curve;

  /// displayTime 프레임의 화면 좌표(화면 안으로 제한) > 선택한 타구의 저장 좌표
  Offset toStoredPosition(Offset framePosition, Duration displayTime) =>
      TrajectoryPointEditing.toStoredPosition(
        selectedFlight,
        framePosition,
        displayTime,
      );

  /// 어느 타구에든 점이 있는지
  bool get hasAnyPoint =>
      flights.any((BallFlight flight) => flight.points.isNotEmpty);

  /// 지금 저장하면 기록될 내용 (점이 없는 타구는 제외)
  ShotContent get currentContent => ShotContent(
    flights: _withoutEmptyFlights(flights),
    style: style,
    selectedPresetId: selectedPresetId,
    isMirrored: isMirrored,
    overlay: overlay,
    trim: trim,
    isTrimAuto: isTrimAuto,
    isTrimChosenByUser: _isTrimChosenByUser,
    clipEdit: clipEdit,
  );

  /// 직접 정한 구간 여부: 타구가 있는 채로 손잡이·전체로 바꿈 (한 번 정하면 유지)
  bool get _isTrimChosenByUser =>
      savedContent.isTrimChosenByUser ||
      (!isTrimAuto &&
          (trim != savedContent.trim ||
              isTrimAuto != savedContent.isTrimAuto) &&
          ShotTrimRange.flightSpansOf(flights).isNotEmpty);

  /// 편집 시작 이후 궤적·스타일·좌우 반전·부가 요소·자르기 구간·영상 편집이 바뀌었는지 (자동 예측 꼬리 차이는 제외)
  bool get hasUnsavedChanges => !currentContent.hasSameUserEditAs(savedContent);

  static List<BallFlight> _withoutEmptyFlights(List<BallFlight> flights) =>
      <BallFlight>[
        for (final BallFlight flight in flights)
          if (flight.points.isNotEmpty) flight,
      ];

  EditorState copyWith({
    List<BallFlight>? flights,
    int? Function()? selectedFlightIndex,
    TrajectoryStyle? style,
    String? Function()? selectedPresetId,
    ShotOverlay? overlay,
    ShotTrimRange? Function()? trim,
    bool? isTrimAuto,
    ShotClipEdit? clipEdit,
    EditorTab? selectedTab,
    bool? isOptionSheetOpen,
    int? Function()? selectedPointIndex,
    bool? isPointRemoveBadgeShown,
    bool? isMirrored,
    bool? isFullPathVisible,
    bool? isTrajectoryVisible,
    double? playbackSpeed,
    bool? canUndo,
    bool? canRedo,
    ShotContent? savedContent,
  }) {
    return EditorState(
      flights: flights ?? this.flights,
      selectedFlightIndex: selectedFlightIndex != null
          ? selectedFlightIndex()
          : this.selectedFlightIndex,
      style: style ?? this.style,
      selectedPresetId: selectedPresetId != null
          ? selectedPresetId()
          : this.selectedPresetId,
      overlay: overlay ?? this.overlay,
      trim: trim != null ? trim() : this.trim,
      isTrimAuto: isTrimAuto ?? this.isTrimAuto,
      clipEdit: clipEdit ?? this.clipEdit,
      selectedTab: selectedTab ?? this.selectedTab,
      isOptionSheetOpen: isOptionSheetOpen ?? this.isOptionSheetOpen,
      selectedPointIndex: selectedPointIndex != null
          ? selectedPointIndex()
          : this.selectedPointIndex,
      // 타구·선택이 바뀌는 변경에서는 삭제 표시를 내림
      isPointRemoveBadgeShown:
          isPointRemoveBadgeShown ??
          (flights == null &&
              selectedFlightIndex == null &&
              selectedPointIndex == null &&
              this.isPointRemoveBadgeShown),
      isMirrored: isMirrored ?? this.isMirrored,
      isFullPathVisible: isFullPathVisible ?? this.isFullPathVisible,
      isTrajectoryVisible: isTrajectoryVisible ?? this.isTrajectoryVisible,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      canUndo: canUndo ?? this.canUndo,
      canRedo: canRedo ?? this.canRedo,
      savedContent: savedContent ?? this.savedContent,
    );
  }
}
