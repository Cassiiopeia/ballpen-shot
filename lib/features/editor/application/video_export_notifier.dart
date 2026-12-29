import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/permission/app_permission_status.dart';
import 'package:ballpen_shot/core/permission/permission_providers.dart';
import 'package:ballpen_shot/features/editor/application/video_export_defaults_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/application/video_export_ports.dart';
import 'package:ballpen_shot/features/editor/application/video_export_request.dart';
import 'package:ballpen_shot/features/editor/application/video_export_service.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/editor/data/platform_exported_video_delivery.dart';
import 'package:ballpen_shot/features/editor/data/pro_video_editor_scene_frame_reader.dart';
import 'package:ballpen_shot/features/editor/data/pro_video_editor_export_engine.dart';
import 'package:ballpen_shot/features/editor/data/pro_video_editor_source_video_reader.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';

final videoExportEngineProvider = Provider<VideoExportEngine>(
  (Ref ref) => ProVideoEditorExportEngine(),
);

final exportedVideoDeliveryProvider = Provider<ExportedVideoDelivery>(
  (Ref ref) => const PlatformExportedVideoDelivery(),
);

final exportSourceVideoReaderProvider = Provider<ExportSourceVideoReader>(
  (Ref ref) => const ProVideoEditorSourceVideoReader(),
);

final videoSceneFrameReaderProvider = Provider<VideoSceneFrameReader>(
  (Ref ref) => const ProVideoEditorSceneFrameReader(),
);

final videoExportServiceProvider = Provider<VideoExportService>(
  (Ref ref) => VideoExportService(
    engine: ref.watch(videoExportEngineProvider),
    resolveWorkDirectory: getTemporaryDirectory,
    fadeOutDuration: TrajectoryFadeOut.duration,
  ),
);

/// 편집 화면의 영상 내보내기 상태 (편집 화면 밖에서 시트를 닫아도 끝까지 진행)
final videoExportProvider =
    NotifierProvider<VideoExportNotifier, VideoExportState>(
      VideoExportNotifier.new,
    );

/// 저장·공유에 넘긴 영상이 아직 쓰이는 중: 시트를 닫아 상태가 비워져도 유지 (임시 파일 지우기 잠금)
final isExportDeliveryPendingProvider =
    NotifierProvider<ExportDeliveryPendingNotifier, bool>(
      ExportDeliveryPendingNotifier.new,
    );

class ExportDeliveryPendingNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void change({required bool isPending}) => state = isPending;
}

/// 영상 내보내기 진행: 시작, 취소, 다시 시도, 보관함 저장·공유, 결과 정리
class VideoExportNotifier extends Notifier<VideoExportState> {
  // 담기가 이보다 오래 걸리면 닫기를 열어 둠
  static const Duration slowSavingThreshold = Duration(seconds: 10);
  // 저장 전에 기다리는 일(광고)의 상한: 광고 SDK 가 끝을 알리지 않아도 저장은 진행
  static const Duration deliveryGateTimeout = Duration(minutes: 2);

  // 다시 시도에 쓰는 마지막 실행
  Future<void> Function()? _lastRun;
  bool _isCancelRequested = false;
  // 마지막 실행이 저장 공간 부족으로 실패함 (여러 개 저장은 여기서 멈춤)
  bool _didRunOutOfStorage = false;
  // 이번 결과를 공유 창으로 보낸 적이 있음 (별점 요청을 미룸)
  bool _hasStartedShare = false;
  bool get hasStartedShare => _hasStartedShare;
  // 만든 뒤 담기의 결과 (시트를 먼저 닫아도 알릴 수 있게, 담는 중이 아니면 null)
  Completer<VideoExportDeliveryNotice>? _autoSaveResult;
  // 지금 만든 영상을 갤러리에 담았을 때 할 일 (저장 이력 기록)
  void Function()? _onSavedToGallery;
  // 진행 중인 전달: "{동작}:{영상 경로}" > 끝남 (자동 저장 중 저장 버튼을 눌러도 두 번 담지 않음)
  final Map<String, Completer<void>> _runningDeliveries =
      <String, Completer<void>>{};

  @override
  VideoExportState build() => const VideoExportState();

  bool get didRunOutOfStorage => _didRunOutOfStorage;

  /// 지금 담는 중인 결과 (담는 중이 아니면 null)
  Future<VideoExportDeliveryNotice>? get pendingAutoSave =>
      _autoSaveResult?.future;

  /// 내보내기 시작: 만드는 중 > 완료 / 실패 / 취소됨 (이미 진행 중이면 무시)
  /// deliveryGate: 저장·공유를 이 일이 끝난 뒤에 실행 (저장 중 광고 위로 권한·공유 창이 뜨지 않게)
  /// onSavedToGallery: 갤러리에 담는 데 성공했을 때 (저장 이력 기록)
  Future<void> start(
    VideoExportRequest request,
    OverlayFrameRasterizer rasterizer, {
    Future<void>? deliveryGate,
    void Function()? onSavedToGallery,
  }) => _run(
    afterAction: request.options.afterAction,
    deliveryGate: deliveryGate,
    onSavedToGallery: onSavedToGallery,
    produce: (VideoExportService service) => service.export(
      request: request,
      rasterizer: rasterizer,
      onProgress: _onProgress,
      onStageChanged: _onStageChanged,
      isCancelRequested: () => _isCancelRequested,
    ),
  );

  /// 여러 타구를 한 영상으로 내보내기
  Future<void> startJoined(
    List<(VideoExportRequest, OverlayFrameRasterizer)> clips,
  ) => _run(
    afterAction: clips.first.$1.options.afterAction,
    stage: VideoExportStage.joining,
    produce: (VideoExportService service) => service.exportJoined(
      clips: clips,
      onProgress: _onProgress,
      isCancelRequested: () => _isCancelRequested,
    ),
  );

  Future<void> _run({
    required ExportAfterAction afterAction,
    required Future<String> Function(VideoExportService service) produce,
    VideoExportStage stage = VideoExportStage.preparingOverlay,
    Future<void>? deliveryGate,
    void Function()? onSavedToGallery,
  }) async {
    if (state.isRunning) return;
    _onSavedToGallery = onSavedToGallery;
    _lastRun = () => _run(
      afterAction: afterAction,
      produce: produce,
      stage: stage,
      onSavedToGallery: onSavedToGallery,
    );
    _isCancelRequested = false;
    _didRunOutOfStorage = false;
    _hasStartedShare = false;
    state = VideoExportState(status: VideoExportStatus.running, stage: stage);
    final VideoExportService service = ref.read(videoExportServiceProvider);
    try {
      final String outputVideoPath = await produce(service);
      if (_isCancelRequested) {
        // 취소 요청 직후 합성이 끝난 경우: 결과를 버림
        await service.deleteExport(outputVideoPath);
        throw const VideoExportCancelledException();
      }
      state = VideoExportState(
        status: VideoExportStatus.completed,
        progress: 1,
        // 담는 동안 단계 문구가 처음으로 돌아가지 않게 유지
        stage: state.stage,
        outputVideoPath: outputVideoPath,
        isSavingAfterExport: afterAction == ExportAfterAction.saveToGallery,
      );
      // 옵션의 저장 후 동작을 이어서 실행 (실패해도 완료 화면에서 다시 고를 수 있음)
      switch (afterAction) {
        case ExportAfterAction.saveToGallery:
          await _saveAfterExport(
            outputVideoPath,
            deliveryGate,
            onSavedToGallery,
          );
        case ExportAfterAction.share:
          await _waitForGate(deliveryGate);
          await share();
      }
    } on VideoExportCancelledException {
      AppLogger.info('video export cancelled', 'stopped by user');
      state = const VideoExportState(status: VideoExportStatus.cancelled);
    } catch (error) {
      _didRunOutOfStorage = FailureReasonClassifier.isStorageFull(error);
      final FailureReason reason = FailureReasonClassifier.classify(error);
      AppLogger.error('video export failed', reason.name, error: error);
      state = VideoExportState(
        status: VideoExportStatus.failed,
        failureReason: reason,
      );
    }
  }

  /// 만든 영상을 이어서 담기: 게이트 > 담기 > 담는 중 해제 (성공·실패 공통)
  /// 게이트를 기다리는 동안 닫아도 파일이 남게, 시작부터 진행 중인 전달로 등록
  Future<void> _saveAfterExport(
    String outputVideoPath,
    Future<void>? deliveryGate,
    void Function()? onSavedToGallery,
  ) async {
    final String pendingKey = 'auto save:$outputVideoPath';
    final Completer<void> finished = Completer<void>();
    final Completer<VideoExportDeliveryNotice> result =
        Completer<VideoExportDeliveryNotice>();
    _beginDelivery(pendingKey, finished);
    _autoSaveResult = result;
    // 광고 시간은 느린 담기에 넣지 않아, 게이트가 끝난 뒤부터 셈
    Timer? slowTimer;
    VideoExportDeliveryNotice notice = VideoExportDeliveryNotice.galleryFailed;
    try {
      await _waitForGate(deliveryGate);
      slowTimer = Timer(slowSavingThreshold, () {
        if (state.outputVideoPath == outputVideoPath) {
          state = state.withSlowSaving();
        }
      });
      notice = await _deliverToGallery(outputVideoPath, onSavedToGallery);
    } finally {
      slowTimer?.cancel();
      _endDelivery(pendingKey, finished);
      if (_autoSaveResult == result) _autoSaveResult = null;
      result.complete(notice);
      if (state.outputVideoPath == outputVideoPath) {
        state = state.withAutoSaveEnded();
      }
    }
  }

  /// 게이트가 실패하거나 끝나지 않아도 저장·공유는 이어 감
  Future<void> _waitForGate(Future<void>? deliveryGate) async {
    if (deliveryGate == null) return;
    try {
      await deliveryGate.timeout(deliveryGateTimeout);
    } catch (error) {
      AppLogger.warning(
        'video export delivery',
        'gate skipped : ${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  /// 취소: 겹침 그림 만들기는 다음 장 전에, 합성은 플러그인 취소로 멈춤
  Future<void> cancel() async {
    if (!state.isRunning) return;
    _isCancelRequested = true;
    await ref.read(videoExportEngineProvider).cancel();
  }

  /// 같은 내용으로 다시 시도 (실패·취소 후)
  Future<void> retry() async => _lastRun?.call();

  /// 완료한 영상을 사진 보관함에 저장: 권한 요청(처음이면 OS 창) > 허용이면 저장
  /// 거절·제한이면 galleryAccessDenied 알림 (영상 저장 시트가 권한 시트를 띄움)
  Future<void> saveToGallery() async {
    final String? outputVideoPath = state.outputVideoPath;
    if (outputVideoPath != null) {
      await _deliverToGallery(outputVideoPath, _onSavedToGallery);
    }
  }

  /// 갤러리에 담기 > 성공이면 저장 이력 기록 (화면을 먼저 닫아도 기록)
  Future<VideoExportDeliveryNotice> _deliverToGallery(
    String videoPath,
    void Function()? onSavedToGallery,
  ) async {
    final VideoExportDeliveryNotice notice = await _deliver(
      videoPath: videoPath,
      deliver: _saveToGalleryWithAccess,
      successNotice: VideoExportDeliveryNotice.savedToGallery,
      failureNotice: VideoExportDeliveryNotice.galleryFailed,
      actionName: 'gallery save',
    );
    if (notice == VideoExportDeliveryNotice.savedToGallery) {
      onSavedToGallery?.call();
    }
    return notice;
  }

  /// 완료한 영상을 공유 시트로 보냄
  Future<void> share() async {
    final String? outputVideoPath = state.outputVideoPath;
    if (outputVideoPath == null) return;
    _hasStartedShare = true;
    await _deliver(
      videoPath: outputVideoPath,
      deliver: ref.read(exportedVideoDeliveryProvider).share,
      successNotice: VideoExportDeliveryNotice.none,
      failureNotice: VideoExportDeliveryNotice.shareFailed,
      actionName: 'share',
    );
  }

  /// 시트를 닫을 때: 대기 상태 > 진행 중인 저장·공유가 끝나면 내보낸 영상 삭제 (만드는 중에는 무시)
  /// 삭제는 뒤에서 함: 시트를 닫은 화면이 전달 끝까지 밀리지 않게
  Future<void> reset() async {
    if (state.isRunning) return;
    final String? outputVideoPath = state.outputVideoPath;
    state = const VideoExportState();
    if (outputVideoPath == null) return;
    // 복사가 끝나기 전에 지우면 갤러리 저장이 조용히 실패
    final List<Future<void>> runningDeliveries = <Future<void>>[
      for (final MapEntry<String, Completer<void>> delivery
          in _runningDeliveries.entries)
        if (delivery.key.endsWith(outputVideoPath)) delivery.value.future,
    ];
    final VideoExportService service = ref.read(videoExportServiceProvider);
    unawaited(
      Future.wait(
        runningDeliveries,
      ).then((_) => service.deleteExport(outputVideoPath)),
    );
  }

  /// 전달 등록: 끝날 때까지 영상 파일을 지우지 않음
  void _beginDelivery(String deliveryKey, Completer<void> finished) {
    _runningDeliveries[deliveryKey] = finished;
    ref.read(isExportDeliveryPendingProvider.notifier).change(isPending: true);
  }

  /// 전달 해제 (성공·실패 공통)
  void _endDelivery(String deliveryKey, Completer<void> finished) {
    _runningDeliveries.remove(deliveryKey);
    finished.complete();
    ref
        .read(isExportDeliveryPendingProvider.notifier)
        .change(isPending: _runningDeliveries.isNotEmpty);
  }

  /// 영상 하나 전달: 결과 알림 반환 (같은 전달이 진행 중이면 none)
  Future<VideoExportDeliveryNotice> _deliver({
    required String videoPath,
    required Future<void> Function(String videoPath) deliver,
    required VideoExportDeliveryNotice successNotice,
    required VideoExportDeliveryNotice failureNotice,
    required String actionName,
  }) async {
    final String deliveryKey = '$actionName:$videoPath';
    if (_runningDeliveries.containsKey(deliveryKey)) {
      return VideoExportDeliveryNotice.none;
    }
    final Completer<void> finished = Completer<void>();
    _beginDelivery(deliveryKey, finished);
    // 같은 알림이 다시 와도 화면이 변화를 알아채도록 먼저 비움
    _noteDelivery(videoPath, VideoExportDeliveryNotice.none);
    VideoExportDeliveryNotice notice = failureNotice;
    try {
      await deliver(videoPath);
      notice = successNotice;
    } on PhotoSaveAccessDeniedException {
      AppLogger.warning('video export $actionName', 'photo access denied');
      notice = VideoExportDeliveryNotice.galleryAccessDenied;
    } catch (error) {
      _didRunOutOfStorage = FailureReasonClassifier.isStorageFull(error);
      AppLogger.error(
        'video export $actionName',
        FailureReasonClassifier.classify(error).name,
        error: error,
      );
    } finally {
      _endDelivery(deliveryKey, finished);
    }
    _noteDelivery(videoPath, notice);
    return notice;
  }

  /// 전달 결과 알림: 그 영상의 화면일 때만 (닫았거나 새로 만든 결과에 덮어쓰지 않음)
  void _noteDelivery(String outputVideoPath, VideoExportDeliveryNotice notice) {
    if (state.outputVideoPath == outputVideoPath) {
      state = state.withDeliveryNotice(notice);
    }
  }

  Future<void> _saveToGalleryWithAccess(String videoPath) async {
    final AppPermissionStatus accessStatus = await ref
        .read(photoSaveAccessProvider)
        .request();
    if (!accessStatus.isGranted) throw const PhotoSaveAccessDeniedException();
    await ref.read(exportedVideoDeliveryProvider).saveToGallery(videoPath);
  }

  void _onStageChanged(VideoExportStage stage) {
    if (state.isRunning) state = state.withStage(stage);
  }

  void _onProgress(double progress) {
    if (state.isRunning) state = state.withProgress(progress);
  }
}

/// 저장에 실제로 쓰는 옵션 (화면 표시와 내보내기가 같이 읽음)
final effectiveVideoExportOptionsProvider = Provider<VideoExportOptions>((
  Ref ref,
) {
  final VideoExportOptions chosen = ref.watch(videoExportOptionsProvider);
  return ref.watch(featureAccessProvider).hasAllExportChoices
      ? chosen
      : chosen.toFreeChoices();
});

/// 영상 저장 옵션 선택 상태: 설정의 기본값에서 시작, 시트를 다시 열어도 마지막 선택 유지
final videoExportOptionsProvider =
    NotifierProvider<VideoExportOptionsNotifier, VideoExportOptions>(
      VideoExportOptionsNotifier.new,
    );

class VideoExportOptionsNotifier extends Notifier<VideoExportOptions> {
  @override
  VideoExportOptions build() => ref.watch(videoExportDefaultsProvider);

  void select(VideoExportOptions options) => state = options;

  /// 지금 값을 기준으로 바꿈 (한 프레임에 칩을 연달아 눌러도 앞 선택이 유지됨)
  void change(VideoExportOptions Function(VideoExportOptions current) apply) =>
      state = apply(state);
}
