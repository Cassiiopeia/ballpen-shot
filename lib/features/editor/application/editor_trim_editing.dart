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

/// 자르기 편집 상태: viewing 보기(자른 구간이 있으면 그 안으로 재생 한정), editing 편집(손잡이 표시, 전체 재생 가능)
enum EditorTrimMode {
  viewing,
  editing;

  bool get isEditing => this == editing;
}

class EditorTrimModeNotifier extends Notifier<EditorTrimMode> {
  @override
  EditorTrimMode build() => EditorTrimMode.viewing;

  void begin() => state = EditorTrimMode.editing;

  void end() => state = EditorTrimMode.viewing;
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

/// 자르기 편집 동작: 손잡이 끌기, 지금 위치를 시작·끝으로, 전체로, 잘리는 타구 경고
abstract final class EditorTrimEditing {
  static const String cutFlightsNoticeSuffix = '개가 일부 잘려요';
  static const String _cutFlightsNoticePrefix = '타구 ';

  /// 손잡이 끌기 중 갱신 (되돌리기는 끌기 시작에 1회)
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

  /// 지금 위치를 시작 또는 끝으로 (되돌리기 1회) > 잘리는 타구 경고
  static void setEdgeAt(
    WidgetRef ref, {
    required bool isStart,
    required Duration position,
    required Duration videoDuration,
  }) {
    ref
        .read(editorProvider.notifier)
        .setTrim(
          ShotTrimRange.withDraggedEdge(
            ref.read(editorProvider).trim,
            isStartDragged: isStart,
            time: position,
            videoDuration: videoDuration,
          ),
        );
    warnIfFlightsCut(ref);
  }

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
