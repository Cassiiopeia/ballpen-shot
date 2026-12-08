import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/permission/permission_providers.dart';
import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_defaults_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_options.dart';
import 'package:ballpen_shot/features/editor/application/video_export_notifier.dart';
import 'package:ballpen_shot/features/editor/application/video_export_service.dart';
import 'package:ballpen_shot/features/editor/application/video_export_state.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_fade_out.dart';

import 'video_export_test_support.dart';
import '../../../support/fake_permission.dart';
import '../../../support/table_test_runner.dart';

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

/// 행마다 새 작업 폴더·가짜 합성기 준비
void _resetFixture() {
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
      photoSaveAccessProvider.overrideWithValue(FakePhotoSaveAccess()),
    ],
  );
  // 다음 행이 전역 변수를 바꾸므로 이번 행의 것을 붙잡아 정리
  final ProviderContainer container = _container;
  final Directory workDirectory = _workDirectory;
  addTearDown(() {
    container.dispose();
    workDirectory.deleteSync(recursive: true);
  });
}

void main() {
  testRows(
    '영상 저장 표: 성공, 실패 분류·정리, 재시도, 취소, 원본 보존',
    <String, Future<void> Function()>{
      '성공: 완료 상태와 결과 영상, 임시 그림은 정리됨': () async {
        _resetFixture();
        await _notifier.start(createTestExportRequest(), _rasterizer);

        expect(_state.status, VideoExportStatus.completed);
        expect(_state.progress, 1);
        expect(File(_state.outputVideoPath!).existsSync(), isTrue);
        // 결과 영상 1개만 남고 겹침 그림은 없음
        expect(_countLeftoverFiles(), 1);
        expect(_engine.renderedFrames, isNotEmpty);
        expect(_engine.renderedIsMirrored, isFalse);
      },
      '겹침 그림은 계획한 구간 수만큼, 좌우 반전은 합성기에 전달': () async {
        _resetFixture();
        await _notifier.start(
          createTestExportRequest(isMirrored: true),
          _rasterizer,
        );

        expect(_rasterizer.sampleTimes.length, _engine.renderedFrames!.length);
        expect(_engine.renderedIsMirrored, isTrue);
      },
      '합성 실패: 사유를 분류해 실패 상태로, 임시 파일은 모두 삭제': () async {
        _resetFixture();
        _engine.errorToThrow = PlatformException(code: 'render_failed');

        await _notifier.start(createTestExportRequest(), _rasterizer);

        expect(_state.status, VideoExportStatus.failed);
        expect(_state.failureReason, FailureReason.platformCall);
        expect(_state.outputVideoPath, isNull);
        expect(_countLeftoverFiles(), 0);
      },
      '실패 뒤 다시 시도하면 같은 내용으로 완료': () async {
        _resetFixture();
        _engine.errorToThrow = PlatformException(code: 'render_failed');
        await _notifier.start(createTestExportRequest(), _rasterizer);
        expect(_state.status, VideoExportStatus.failed);

        _engine.errorToThrow = null;
        await _notifier.retry();

        expect(_state.status, VideoExportStatus.completed);
      },
      '겹침 그림 만드는 중 취소: 취소됨 상태, 합성은 시작하지 않고 파일 삭제': () async {
        _resetFixture();
        _rasterizer.onBeforeRasterize = (int createdFrameCount) {
          if (createdFrameCount == 3) _notifier.cancel();
        };

        await _notifier.start(createTestExportRequest(), _rasterizer);

        expect(_state.status, VideoExportStatus.cancelled);
        expect(_rasterizer.sampleTimes.length, 4);
        expect(_engine.renderedFrames, isNull);
        expect(_countLeftoverFiles(), 0);
      },
      '합성 중 취소: 합성기에 취소를 전달하고 취소됨 상태': () async {
        _resetFixture();
        _engine
          ..shouldWaitForCancel = true
          ..onRenderStarted = () => _notifier.cancel();

        await _notifier.start(createTestExportRequest(), _rasterizer);

        expect(_state.status, VideoExportStatus.cancelled);
        expect(_engine.cancelCallCount, 1);
        expect(_countLeftoverFiles(), 0);
      },
      '보관함 저장 성공·실패와 공유 실패를 알림 상태로 남김': () async {
        _resetFixture();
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
      },
      '설정의 영상 저장 기본값은 다음 실행의 저장 옵션 시작 값': () async {
        final MemoryAppPreferenceStore store = MemoryAppPreferenceStore();
        ProviderContainer createLaunch() => ProviderContainer(
          overrides: [appPreferenceStoreProvider.overrideWithValue(store)],
        );
        final ProviderContainer first = createLaunch();
        addTearDown(first.dispose);
        await first
            .read(videoExportDefaultsProvider.notifier)
            .change(
              (VideoExportOptions current) => current.copyWith(
                resolution: ExportResolution.p720,
                playbackSpeed: ExportPlaybackSpeed.half,
              ),
            );

        final ProviderContainer second = createLaunch();
        addTearDown(second.dispose);
        second.listen(videoExportOptionsProvider, (_, _) {});
        await pumpEventQueue();

        final VideoExportOptions options = second.read(
          videoExportOptionsProvider,
        );
        expect(options.resolution, ExportResolution.p720);
        expect(options.playbackSpeed, ExportPlaybackSpeed.half);
        expect(options.isTrajectoryIncluded, isTrue);
      },
      'reset: 결과 영상 삭제 후 대기 상태': () async {
        _resetFixture();
        await _notifier.start(createTestExportRequest(), _rasterizer);
        final String outputVideoPath = _state.outputVideoPath!;

        await _notifier.reset();

        expect(_state.status, VideoExportStatus.idle);
        expect(File(outputVideoPath).existsSync(), isFalse);
      },
      '원본 영상 경로는 합성기가 읽기만 함 (원본 파일을 만들거나 지우지 않음)': () async {
        _resetFixture();
        final File sourceVideo = File('${_workDirectory.path}/source.mp4')
          ..writeAsBytesSync(const <int>[7]);
        await _notifier.start(
          createTestExportRequest(sourceVideoPath: sourceVideo.path),
          _rasterizer,
        );
        await _notifier.reset();

        expect(sourceVideo.readAsBytesSync(), const <int>[7]);
      },
    },
  );
}
