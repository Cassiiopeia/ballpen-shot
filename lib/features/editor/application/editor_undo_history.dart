import 'package:ballpen_shot/features/library/domain/shot_clip_edit.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';
import 'package:ballpen_shot/features/shot_overlay/domain/shot_overlay.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 되돌리기 한 단계: 타구 목록, 선택한 타구, 스타일, 프리셋 선택, 부가 요소, 자르기 구간, 영상 편집
typedef EditorEditSnapshot = ({
  List<BallFlight> flights,
  int? selectedFlightIndex,
  TrajectoryStyle style,
  String? selectedPresetId,
  ShotOverlay overlay,
  ShotTrimRange? trim,
  bool isTrimAuto,
  ShotClipEdit clipEdit,
});

/// 되돌리기·다시 실행 기록: 편집 직전 모습을 쌓고, 되돌리면 현재 모습을 다시 실행 쪽으로 넘김
class EditorUndoHistory<Snapshot> {
  EditorUndoHistory({required this.maximumDepth});

  // 되돌리기 최대 단계 (넘으면 가장 오래된 것부터 버림)
  final int maximumDepth;

  final List<Snapshot> _undoStack = <Snapshot>[];
  final List<Snapshot> _redoStack = <Snapshot>[];

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  // 쌓인 되돌리기 단계 수
  int get undoDepth => _undoStack.length;

  /// depth 위에 쌓인 지점을 위에서부터 버림 (isDiscardable 이 아닌 지점에서 멈춤)
  void discardAbove(int depth, bool Function(Snapshot snapshot) isDiscardable) {
    while (_undoStack.length > depth && isDiscardable(_undoStack.last)) {
      _undoStack.removeLast();
    }
  }

  /// 편집 직전 모습 기록 (다시 실행 기록은 비움)
  void record(Snapshot snapshotBeforeEdit) {
    _undoStack.add(snapshotBeforeEdit);
    if (_undoStack.length > maximumDepth) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  /// 되돌릴 모습 꺼내기 (현재 모습은 다시 실행 쪽으로), 기록이 없으면 null
  Snapshot? takeUndo(Snapshot current) {
    if (_undoStack.isEmpty) return null;
    _redoStack.add(current);
    return _undoStack.removeLast();
  }

  /// 다시 실행할 모습 꺼내기 (현재 모습은 되돌리기 쪽으로), 기록이 없으면 null
  Snapshot? takeRedo(Snapshot current) {
    if (_redoStack.isEmpty) return null;
    _undoStack.add(current);
    return _redoStack.removeLast();
  }

  /// 편집이 아닌 변화(분석 초안 타구)를 쌓인 기록에도 반영
  void rewrite(Snapshot Function(Snapshot snapshot) change) {
    for (final List<Snapshot> stack in <List<Snapshot>>[
      _undoStack,
      _redoStack,
    ]) {
      for (int index = 0; index < stack.length; index++) {
        stack[index] = change(stack[index]);
      }
    }
  }

  void clear() {
    _undoStack.clear();
    _redoStack.clear();
  }
}
