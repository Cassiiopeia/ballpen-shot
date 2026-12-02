import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_service.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/ball_flight.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';

import 'video_export_test_support.dart';

late Directory _workDirectory;
late FakeVideoExportEngine _engine;
late FakeExportedVideoDelivery _delivery;
late FakeOverlayFrameRasterizer _rasterizer;
late ProviderContainer _container;

VideoExportNotifier get _notifier =>
    _container.read(videoExportProvider.notifier);

VideoExportState get _state => _container.read(videoExportProvider);

/// 작업 폴더 아래 남은 파일 수 (임시 그림·결과 정리 확인용)
int _countLeftoverFiles() =>
    _workDirectory.listSync(recursive: true).whereType<File>().length;

void main() {
  setUp(() {
    _workDirectory = Directory.systemTemp.createTempSync('video_export_test');
    _engine = FakeVideoExportEngine();
    _delivery = FakeExportedVideoDelivery();
    _rasterizer = FakeOverlayFrameRasterizer();
    _container = ProviderContainer(
      overrides: [
        videoExportServiceProvider.overrideWithValue(
          VideoExportService(
            engine: _engine,
            resolveWorkDirectory: () async => _workDirectory,
            fadeOutDuration: TrajectoryFadeOut.duration,
          ),
        ),
        videoExportEngineProvider.overrideWithValue(_engine),
        exportedVideoDeliveryProvider.overrideWithValue(_delivery),
      ],
    );
    addTearDown(() {
      _container.dispose();
      _workDirectory.deleteSync(recursive: true);
    });
  });

  test('성공: 완료 상태와 결과 영상, 임시 그림은 정리됨', () async {
    await _notifier.start(createTestExportRequest(), _rasterizer);

    expect(_state.status, VideoExportStatus.completed);
    expect(_state.progress, 1);
    expect(File(_state.outputVideoPath!).existsSync(), isTrue);
    // 결과 영상 1개만 남고 겹침 그림은 없음
    expect(_countLeftoverFiles(), 1);
    expect(_engine.renderedFrames, isNotEmpty);
    expect(_engine.renderedIsMirrored, isFalse);
  });

  test('겹침 그림은 계획한 구간 수만큼, 좌우 반전은 합성기에 전달', () async {
    await _notifier.start(
      createTestExportRequest(isMirrored: true),
      _rasterizer,
    );

    expect(_rasterizer.sampleTimes.length, _engine.renderedFrames!.length);
    expect(_engine.renderedIsMirrored, isTrue);
  });

  test('합성 실패: 사유를 분류해 실패 상태로, 임시 파일은 모두 삭제', () async {
    _engine.errorToThrow = PlatformException(code: 'render_failed');

    await _notifier.start(createTestExportRequest(), _rasterizer);

    expect(_state.status, VideoExportStatus.failed);
    expect(_state.failureReason, FailureReason.platformCall);
    expect(_state.outputVideoPath, isNull);
    expect(_countLeftoverFiles(), 0);
  });

  test('저장 공간 문제는 fileAccess로 분류', () async {
    _engine.errorToThrow = const FileSystemException('disk full');

    await _notifier.start(createTestExportRequest(), _rasterizer);

    expect(_state.failureReason, FailureReason.fileAccess);
  });

  test('실패 뒤 다시 시도하면 같은 내용으로 완료', () async {
    _engine.errorToThrow = PlatformException(code: 'render_failed');
    await _notifier.start(createTestExportRequest(), _rasterizer);
    expect(_state.status, VideoExportStatus.failed);

    _engine.errorToThrow = null;
    await _notifier.retry();

    expect(_state.status, VideoExportStatus.completed);
  });

  test('그릴 궤적이 없으면 invalidState로 실패 (합성기 호출 없음)', () async {
    await _notifier.start(
      createTestExportRequest(flights: <BallFlight>[]),
      _rasterizer,
    );

    expect(_state.status, VideoExportStatus.failed);
    expect(_state.failureReason, FailureReason.invalidState);
    expect(_engine.renderedFrames, isNull);
  });

  test('겹침 그림 만드는 중 취소: 취소됨 상태, 합성은 시작하지 않고 파일 삭제', () async {
    _rasterizer.onBeforeRasterize = (int createdFrameCount) {
      if (createdFrameCount == 3) _notifier.cancel();
    };

    await _notifier.start(createTestExportRequest(), _rasterizer);

    expect(_state.status, VideoExportStatus.cancelled);
    expect(_rasterizer.sampleTimes.length, 4);
    expect(_engine.renderedFrames, isNull);
    expect(_countLeftoverFiles(), 0);
  });

  test('합성 중 취소: 합성기에 취소를 전달하고 취소됨 상태', () async {
    _engine
      ..shouldWaitForCancel = true
      ..onRenderStarted = () => _notifier.cancel();

    await _notifier.start(createTestExportRequest(), _rasterizer);

    expect(_state.status, VideoExportStatus.cancelled);
    expect(_engine.cancelCallCount, 1);
    expect(_countLeftoverFiles(), 0);
  });

  test('취소 뒤 다시 시도하면 완료', () async {
    _engine
      ..shouldWaitForCancel = true
      ..onRenderStarted = () => _notifier.cancel();
    await _notifier.start(createTestExportRequest(), _rasterizer);
    expect(_state.status, VideoExportStatus.cancelled);

    _engine
      ..shouldWaitForCancel = false
      ..onRenderStarted = null;
    await _notifier.retry();

    expect(_state.status, VideoExportStatus.completed);
  });

  test('진행률은 겹침 그림 20% 뒤 합성 80%로 이어짐', () async {
    final List<double> progresses = <double>[];
    _container.listen<VideoExportState>(videoExportProvider, (
      _,
      VideoExportState next,
    ) {
      if (next.isRunning) progresses.add(next.progress);
    });

    await _notifier.start(createTestExportRequest(), _rasterizer);

    expect(progresses, isNotEmpty);
    for (var index = 1; index < progresses.length; index++) {
      expect(progresses[index], greaterThanOrEqualTo(progresses[index - 1]));
    }
    // 합성 절반 = 0.2 + 0.8 * 0.5
    expect(progresses, contains(closeTo(0.6, 1e-9)));
    expect(progresses.last, closeTo(1, 1e-9));
  });

  test('보관함 저장 성공·실패와 공유 실패를 알림 상태로 남김', () async {
    await _notifier.start(createTestExportRequest(), _rasterizer);
    final String outputVideoPath = _state.outputVideoPath!;

    // 기본 저장 후 동작(갤러리 저장)이 완료 직후 자동 실행됨
    expect(_delivery.galleryPaths, <String>[outputVideoPath]);
    expect(_state.deliveryNotice, VideoExportDeliveryNotice.savedToGallery);

    _delivery.errorToThrow = PlatformException(code: 'access_denied');
    await _notifier.saveToGallery();
    expect(_state.deliveryNotice, VideoExportDeliveryNotice.galleryFailed);

    await _notifier.share();
    expect(_state.deliveryNotice, VideoExportDeliveryNotice.shareFailed);
    // 전달에 실패해도 완료 상태와 영상은 유지
    expect(_state.status, VideoExportStatus.completed);
  });

  test('reset: 결과 영상 삭제 후 대기 상태', () async {
    await _notifier.start(createTestExportRequest(), _rasterizer);
    final String outputVideoPath = _state.outputVideoPath!;

    await _notifier.reset();

    expect(_state.status, VideoExportStatus.idle);
    expect(File(outputVideoPath).existsSync(), isFalse);
  });

  test('원본 영상 경로는 합성기가 읽기만 함 (원본 파일을 만들거나 지우지 않음)', () async {
    final File sourceVideo = File('${_workDirectory.path}/source.mp4')
      ..writeAsBytesSync(const <int>[7]);
    await _notifier.start(
      createTestExportRequest(sourceVideoPath: sourceVideo.path),
      _rasterizer,
    );
    await _notifier.reset();

    expect(sourceVideo.readAsBytesSync(), const <int>[7]);
  });

  test('오버레이 크기는 긴 변이 1280', () {
    expect(VideoExportService.overlaySizePixels(9 / 16), (720, 1280));
    expect(VideoExportService.overlaySizePixels(16 / 9), (1280, 720));
    expect(VideoExportService.overlaySizePixels(0), (1280, 1280));
  });
}
