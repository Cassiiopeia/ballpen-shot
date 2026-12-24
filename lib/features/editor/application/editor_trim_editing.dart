import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/editor/application/editor_notice_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_notifier.dart';
import 'package:ballpen_shot/features/editor/application/editor_state.dart';
import 'package:ballpen_shot/features/library/domain/shot_trim_range.dart';

/// 자르기 편집 중인지 (화면 상태, 저장하지 않음): 켜면 필름에 양 끝 손잡이가 나오고 재생 한정이 풀림
final editorTrimModeProvider =
    NotifierProvider.autoDispose<EditorTrimModeNotifier, EditorTrimMode>(
      EditorTrimModeNotifier.new,
    );

/// 자르기 편집 상태: viewing 보기(자른 구간이 있으면 그 안으로 재생 한정), editing 편집(자르기 판 표시, 전체 재생 가능)
enum EditorTrimMode {
  viewing,
  editing;

  bool get isEditing => this == editing;
}

class EditorTrimModeNotifier extends Notifier<EditorTrimMode> {
  // 편집 시작 때 구간과 자동 여부 (취소하면 되돌림)
  ShotTrimRange? _trimBefore;
  bool _isTrimAutoBefore = false;

  @override
  EditorTrimMode build() => EditorTrimMode.viewing;

  /// 편집 시작
  void begin() {
    final EditorState editorState = ref.read(editorProvider);
    _trimBefore = editorState.trim;
    _isTrimAutoBefore = editorState.isTrimAuto;
    state = EditorTrimMode.editing;
  }

  void end() => state = EditorTrimMode.viewing;

  void cancel() {
    ref
        .read(editorProvider.notifier)
        .setTrim(
          _trimBefore,
          shouldRecordUndo: false,
          isAuto: _isTrimAutoBefore,
        );
    end();
  }
}

/// 재생·이동이 머물 구간: 자른 구간 (자르기 편집 중이거나 자르지 않았으면 null = 전체)
final editorPlayableRangeProvider =
    Provider.autoDispose<({Duration start, Duration end})?>((Ref ref) {
      final ShotTrimRange? trim = ref.watch(
        editorProvider.select((EditorState state) => state.trim),
      );
      final bool isEditing = ref.watch(editorTrimModeProvider).isEditing;
      if (trim == null || isEditing) return null;
      return (start: trim.start, end: trim.end);
    });

/// 자르기 편집 동작: 자동 켜고 끄기, 손잡이 끌기, 전체로, 잘리는 타구 경고
abstract final class EditorTrimEditing {
  static const String cutFlightsNoticeSuffix = '개가 일부 잘려요';
  static const String _cutFlightsNoticePrefix = '타구 ';

  /// 가위 한 번: 자동이면 전체로, 아니면 고른 타구의 자동 구간으로
  /// 자동 구간을 정할 타구가 없으면 false (자르기 판을 열어야 함)
  static bool toggleAuto(WidgetRef ref, {required Duration videoDuration}) {
    final EditorState state = ref.read(editorProvider);
    if (state.isTrimAuto) {
      ref.read(editorProvider.notifier).setTrim(null);
      return true;
    }
    final ShotTrimRange? suggestion = _suggestion(state, videoDuration);
    if (suggestion == null) return false;
    ref.read(editorProvider.notifier).setTrim(suggestion, isAuto: true);
    return true;
  }

  /// 고른 타구의 자동 구간 (고른 타구가 없으면 null = 지금 구간 유지)
  static ShotTrimRange? selectedSuggestion(
    EditorState state,
    Duration videoDuration,
  ) => state.selectedFlightIndex == null
      ? null
      : _suggestion(state, videoDuration);

  /// 고른 타구의 자동 구간이 바뀜 > 자동인 동안만 따라감 (되돌리기 기록 없음)
  static void followSelectedFlight(WidgetRef ref, ShotTrimRange? suggestion) {
    if (suggestion == null || !ref.read(editorProvider).isTrimAuto) return;
    ref
        .read(editorProvider.notifier)
        .setTrim(suggestion, shouldRecordUndo: false, isAuto: true);
  }

  static ShotTrimRange? _suggestion(
    EditorState state,
    Duration videoDuration,
  ) => ShotTrimRange.suggestedFor(
    state.flights,
    videoDuration: videoDuration,
    selectedFlightIndex: state.selectedFlightIndex,
  );

  /// 손잡이 끌기 중 갱신 (취소는 편집 시작 값으로)
  static void dragEdge(
    WidgetRef ref, {
    required bool isStart,
    required Duration time,
    required Duration videoDuration,
  }) => ref
      .read(editorProvider.notifier)
      .setTrim(
        ShotTrimRange.withDraggedEdge(
          ref.read(editorProvider).trim,
          isStartDragged: isStart,
          time: time,
          videoDuration: videoDuration,
        ),
        shouldRecordUndo: false,
      );

  /// 전체 구간으로 (되돌리기 1회)
  static void clear(WidgetRef ref) =>
      ref.read(editorProvider.notifier).setTrim(null);

  /// 구간 밖으로 일부가 잘리는 타구가 있으면 알림 (막지는 않음)
  static void warnIfFlightsCut(WidgetRef ref) {
    final EditorState state = ref.read(editorProvider);
    final int cutCount = state.trim?.countCutFlights(state.flights) ?? 0;
    if (cutCount == 0) return;
    ref
        .read(editorNoticeProvider.notifier)
        .showInfo('$_cutFlightsNoticePrefix$cutCount$cutFlightsNoticeSuffix');
  }
}
