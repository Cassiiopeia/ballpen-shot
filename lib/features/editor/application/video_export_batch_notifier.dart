import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/application/video_export_request.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';

/// 여러 개 저장의 한 건: 요청, 겹침 그림, 저장에 성공했을 때 할 일
typedef VideoExportBatchItem = ({
  VideoExportRequest request,
  OverlayFrameRasterizer rasterizer,
  void Function() onSavedToGallery,
});

/// 여러 개 저장 상태: 이번에 도는 목록, 지금 순번(0부터), 저장한 건
@immutable
class VideoExportBatchState {
  const VideoExportBatchState({
    this.items = const <VideoExportBatchItem>[],
    this.queue = const <int>[],
    this.position = 0,
    this.savedIndexes = const <int>{},
    this.failedIndexes = const <int>{},
    this.excludedCount = 0,
    this.isRunning = false,
    this.isStopRequested = false,
  });

  final List<VideoExportBatchItem> items;
  // 이번에 저장할 items 번호 (처음: 전체, 다시 시도: 남은 것)
  final List<int> queue;
  final int position;
  final Set<int> savedIndexes;
  // 해 봤지만 저장하지 못한 items 번호
  final Set<int> failedIndexes;
  // 저장할 선이 없어 처음부터 뺀 샷 수
  final int excludedCount;
  final bool isRunning;
  final bool isStopRequested;

  bool get isActive => items.isNotEmpty || excludedCount > 0;

  /// 지금 건이 이번 목록의 마지막인지
  bool get isLastInQueue => position >= queue.length - 1;

  /// 담기가 오래 걸릴 때 닫아도 남은 샷이 말없이 버려지지 않는지 (마지막 건이거나 멈춤을 확인한 뒤)
  bool get isSafeToCloseWhileSaving => isLastInQueue || isStopRequested;

  /// 지금 건 뒤에 저장하지 않고 남는 수
  int get countAfterCurrent => queue.isEmpty ? 0 : queue.length - position - 1;

  /// 남은 것 중 아직 해 보지 않은 것이 있는지
  bool get hasUnattempted => items.length > savedCount + failedIndexes.length;

  int get savedCount => savedIndexes.length;

  int get remainingCount => items.length - savedCount;

  /// 전체 진행률 하나: (끝난 수 + 지금 건 진행률) / 이번 목록 수
  double toOverallProgress(double itemProgress) =>
      queue.isEmpty ? 0 : (position + itemProgress) / queue.length;

  VideoExportBatchState copyWith({
    List<int>? queue,
    int? position,
    Set<int>? savedIndexes,
    Set<int>? failedIndexes,
    bool? isRunning,
    bool? isStopRequested,
  }) => VideoExportBatchState(
    items: items,
    queue: queue ?? this.queue,
    position: position ?? this.position,
    savedIndexes: savedIndexes ?? this.savedIndexes,
    failedIndexes: failedIndexes ?? this.failedIndexes,
    excludedCount: excludedCount,
    isRunning: isRunning ?? this.isRunning,
    isStopRequested: isStopRequested ?? this.isStopRequested,
  );
}

final videoExportBatchProvider =
    NotifierProvider<VideoExportBatchNotifier, VideoExportBatchState>(
      VideoExportBatchNotifier.new,
    );

/// 화면 자동 꺼짐 막기
final exportScreenAwakeProvider = Provider<Future<void> Function(bool)>(
  (Ref ref) =>
      (bool isAwake) => WakelockPlus.toggle(enable: isAwake),
);

/// 저장 시트를 끌거나 뒤로 가서 닫을 수 없는지 (묶음은 끝날 때까지, 담기가 오래 걸리면 열림)
final exportDismissLockProvider = Provider<bool>((Ref ref) {
  final VideoExportState export = ref.watch(videoExportProvider);
  final VideoExportBatchState batch = ref.watch(videoExportBatchProvider);
  return batch.isActive
      ? batch.isRunning &&
            !(export.isSavingSlow && batch.isSafeToCloseWhileSaving)
      : export.isDismissLocked;
});

/// 여러 타구를 하나씩 갤러리에 저장: 내보내기 1건을 차례로 실행, 한 건 실패는 건너뜀
/// 저장 공간 부족·사진 권한 없음처럼 뒤도 모두 실패할 때만 멈춤, 도는 동안 화면 켜 둠
class VideoExportBatchNotifier extends Notifier<VideoExportBatchState> {
  // 닫은 뒤 끝난 옛 묶음이 새 묶음을 건드리지 않게 하는 번호
  int _generation = 0;

  @override
  VideoExportBatchState build() => const VideoExportBatchState();

  /// 새 묶음 시작 (deliveryGate: 첫 건 담기 전에 한 번만 기다림)
  Future<void> start(
    List<VideoExportBatchItem> items, {
    int excludedCount = 0,
    Future<void>? deliveryGate,
  }) async {
    if (state.isRunning) return;
    state = VideoExportBatchState(items: items, excludedCount: excludedCount);
    await _run(<int>[
      for (int index = 0; index < items.length; index++) index,
    ], deliveryGate);
  }

  /// 저장하지 못한 건만 다시: 아직 해 보지 않은 것 먼저, 그다음 실패한 것
  Future<void> saveRemaining() async {
    if (state.isRunning) return;
    final List<int> remaining = <int>[
      for (int index = 0; index < state.items.length; index++)
        if (!state.savedIndexes.contains(index)) index,
    ];
    await _run(<int>[
      ...remaining.where((int index) => !state.failedIndexes.contains(index)),
      ...remaining.where(state.failedIndexes.contains),
    ], null);
  }

  /// 남은 건 멈춤: 만드는 중인 건은 취소, 담는 중인 건은 끝까지 담음
  Future<void> stop() async {
    if (!state.isRunning) return;
    state = state.copyWith(isStopRequested: true);
    await ref.read(videoExportProvider.notifier).cancel();
  }

  /// 시트를 닫을 때: 남은 건은 멈추고 비움
  Future<void> clear() async {
    if (!state.isActive) return;
    await stop();
    _generation++;
    state = const VideoExportBatchState();
  }

  Future<void> _run(List<int> queue, Future<void>? deliveryGate) async {
    if (queue.isEmpty) return;
    final int generation = ++_generation;
    final VideoExportNotifier exporter = ref.read(videoExportProvider.notifier);
    state = state.copyWith(
      queue: queue,
      position: 0,
      isRunning: true,
      isStopRequested: false,
    );
    for (int position = 0; position < queue.length; position++) {
      if (state.isStopRequested) break;
      // 다른 작업이 껐을 수 있어 건마다 다시 켬
      await _keepScreenAwake(true);
      // 앞 건의 임시 영상 정리 (마지막 건은 완료 카드에 쓰고 시트를 닫을 때 정리)
      await exporter.reset();
      if (generation != _generation) break;
      state = state.copyWith(position: position);
      final int index = queue[position];
      final VideoExportBatchItem batchItem = state.items[index];
      bool isSaved = false;
      await exporter.start(
        batchItem.request,
        batchItem.rasterizer,
        deliveryGate: position == 0 ? deliveryGate : null,
        onSavedToGallery: () {
          isSaved = true;
          batchItem.onSavedToGallery();
        },
      );
      if (generation != _generation) break;
      if (isSaved) {
        state = state.copyWith(
          savedIndexes: <int>{...state.savedIndexes, index},
          failedIndexes: state.failedIndexes.difference(<int>{index}),
        );
        continue;
      }
      // 멈춤으로 취소한 건은 실패가 아님
      if (state.isStopRequested) break;
      state = state.copyWith(
        failedIndexes: <int>{...state.failedIndexes, index},
      );
      // 저장 공간·사진 권한이 없으면 남은 건도 담지 못함
      final bool isAccessDenied =
          ref.read(videoExportProvider).deliveryNotice ==
          VideoExportDeliveryNotice.galleryAccessDenied;
      if (isAccessDenied || exporter.didRunOutOfStorage) break;
    }
    await _keepScreenAwake(false);
    if (generation != _generation) return;
    AppLogger.info(
      'video export batch',
      'saved ${state.savedCount}/${state.items.length}',
    );
    state = state.copyWith(isRunning: false);
  }

  /// 화면 켜 두기 (실패해도 저장은 계속)
  Future<void> _keepScreenAwake(bool isAwake) async {
    try {
      await ref.read(exportScreenAwakeProvider)(isAwake);
    } catch (error) {
      AppLogger.warning(
        'video export batch',
        'screen awake failed',
        error: error,
      );
    }
  }
}
