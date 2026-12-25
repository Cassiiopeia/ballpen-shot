import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/video_import/application/pick_copy_canceller.dart';
import 'package:ballpen_shot/features/video_import/application/video_import_state.dart';

final videoImportProvider =
    NotifierProvider<VideoImportNotifier, VideoImportState>(
      VideoImportNotifier.new,
    );

/// 가져오기 진행 상태: 단계 전환, 취소 요청, 중간에 끊긴 실행 기록(다음 실행 때 한 번 안내)
/// 기록 = 시작 시 "전체,끝낸 수", 영상마다 갱신, 정상 끝·취소·공간 부족 멈춤 때 지움
class VideoImportNotifier extends Notifier<VideoImportState> {
  static const String _logTag = 'video import';
  // preferences.json: 진행 중인 가져오기 "전체,끝낸 수" (없으면 진행 중 아님)
  static const String runningRecordPreferenceKey = 'runningVideoImport';
  // 취소 안내를 보여 주는 시간
  static const Duration cancelledNoticeDuration = Duration(seconds: 3);
  // 끝까지 넣은 뒤 12/12 가득을 보여 주는 시간 (분석 카드로 바뀌기 전)
  static const Duration completedHoldDuration = Duration(milliseconds: 900);

  Timer? _noticeTimer;
  bool _isCancelRequested = false;

  bool get isCancelRequested => _isCancelRequested;

  @override
  VideoImportState build() {
    ref.onDispose(() => _noticeTimer?.cancel());
    return const VideoImportState();
  }

  AppPreferenceStore get _store => ref.read(appPreferenceStoreProvider);

  /// 고른 영상을 기기로 가져오는 중 (개수는 아직 모름), 이미 실행 중이면 그대로
  void beginPreparing() {
    if (state.isRunning) return;
    _noticeTimer?.cancel();
    _isCancelRequested = false;
    state = const VideoImportState(phase: VideoImportPhase.preparing);
  }

  /// 가져오기 없이 끝남 (한 개 열기, 고르기 취소): 안내 없이 처음 상태로
  void resetToIdle() {
    if (state.phase == VideoImportPhase.preparing) {
      _isCancelRequested = false;
      state = const VideoImportState();
    }
  }

  /// 개수가 정해짐 > 하나씩 넣기 시작 + 끊김 기록 시작
  Future<void> beginImporting(int totalCount) async {
    state = VideoImportState(
      phase: VideoImportPhase.importing,
      totalCount: totalCount,
    );
    await _writeRecord(totalCount, 0);
  }

  /// 영상 하나가 보관함에 들어옴 (기록도 같이 갱신)
  Future<void> markImported() async {
    state = state.copyWith(importedCount: state.importedCount + 1);
    await _writeRecord(state.totalCount, state.importedCount);
  }

  /// 취소 요청: 지금 영상까지만 하고 멈춤 (이미 들어온 것은 그대로)
  void requestCancel() {
    if (!state.isRunning) return;
    _isCancelRequested = true;
    AppLogger.info(_logTag, 'cancel requested');
    // 기기로 복사하는 중이면 남은 복사도 멈춤
    if (state.phase == VideoImportPhase.preparing) {
      unawaited(PickCopyCanceller.cancel());
    }
  }

  /// 끝까지 넣음: 전체/전체를 가득 채워 잠깐 보인 뒤 처음 상태 (분석 카드가 이어받음)
  Future<void> finish() async {
    _isCancelRequested = false;
    await _clearRecord();
    if (state.phase != VideoImportPhase.importing) {
      state = const VideoImportState();
      return;
    }
    state = state.copyWith(phase: VideoImportPhase.completed);
    _scheduleReturnToIdle(VideoImportPhase.completed, completedHoldDuration);
  }

  /// 취소로 멈춤: "n개 가져왔어요"를 잠깐 보이고 처음 상태로
  Future<void> finishCancelled() async {
    _isCancelRequested = false;
    state = state.copyWith(phase: VideoImportPhase.cancelled);
    await _clearRecord();
    _scheduleReturnToIdle(VideoImportPhase.cancelled, cancelledNoticeDuration);
  }

  /// 일정 시간 뒤 그 단계가 아직이면 처음 상태로 (그 사이 새 가져오기가 시작됐으면 그대로)
  void _scheduleReturnToIdle(VideoImportPhase phase, Duration delay) {
    _noticeTimer?.cancel();
    _noticeTimer = Timer(delay, () {
      if (state.phase == phase) state = const VideoImportState();
    });
  }

  /// 저장 공간 부족으로 멈춤: 안내는 다음에 고를 때까지 남김
  Future<void> finishForLowSpace() async {
    _isCancelRequested = false;
    state = state.copyWith(
      phase: VideoImportPhase.stoppedForLowSpace,
      notImportedCount: state.totalCount - state.importedCount,
    );
    await _clearRecord();
  }

  /// 저장 실패로 멈춤: 이미 들어온 영상은 그대로, 안내는 다음에 고를 때까지 남김
  Future<void> finishForSaveFailure() async {
    _isCancelRequested = false;
    state = state.copyWith(
      phase: VideoImportPhase.stoppedForSaveFailure,
      notImportedCount: state.totalCount - state.importedCount,
    );
    await _clearRecord();
  }

  /// 시작할 때 한 번: 지난 실행이 중간에 끊겼고 빠진 영상이 있으면 그 수 안내 (없으면 아무 말 없음)
  Future<void> restoreInterruptedRun() async {
    if (state.phase != VideoImportPhase.idle) return;
    try {
      final String? record = await _store.readString(
        runningRecordPreferenceKey,
      );
      if (record == null || record.isEmpty) return;
      await _clearRecord();
      final List<int?> numbers = record.split(',').map(int.tryParse).toList();
      if (numbers.length != 2 || numbers.contains(null)) return;
      final int missingCount = numbers[0]! - numbers[1]!;
      if (missingCount <= 0 || state.phase != VideoImportPhase.idle) return;
      state = VideoImportState(
        phase: VideoImportPhase.interrupted,
        notImportedCount: missingCount,
      );
      AppLogger.info(
        _logTag,
        'previous run interrupted : missing=$missingCount',
      );
    } catch (error) {
      AppLogger.warning(_logTag, 'restore failed', error: error);
    }
  }

  /// 안내를 닫음 (새로 고르기 시작 등)
  void dismissNotice() {
    if (state.phase == VideoImportPhase.stoppedForLowSpace ||
        state.phase == VideoImportPhase.stoppedForSaveFailure ||
        state.phase == VideoImportPhase.interrupted) {
      state = const VideoImportState();
    }
  }

  Future<void> _writeRecord(int totalCount, int importedCount) async {
    try {
      await _store.writeString(
        runningRecordPreferenceKey,
        '$totalCount,$importedCount',
      );
    } catch (error) {
      AppLogger.warning(_logTag, 'record write failed', error: error);
    }
  }

  Future<void> _clearRecord() async {
    try {
      await _store.writeString(runningRecordPreferenceKey, '');
    } catch (error) {
      AppLogger.warning(_logTag, 'record clear failed', error: error);
    }
  }
}
