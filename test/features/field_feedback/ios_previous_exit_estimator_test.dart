import 'dart:async';
import 'dart:io';

import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit_reader.dart';
import 'package:ballpen_shot/features/field_feedback/application/ios_exit_diagnostics_reader.dart';
import 'package:ballpen_shot/features/field_feedback/application/ios_previous_exit_estimator.dart';
import 'package:ballpen_shot/features/field_feedback/application/previous_process_report.dart';
import 'package:ballpen_shot/features/field_feedback/data/app_log_file_store.dart';
import 'package:ballpen_shot/features/field_feedback/data/last_analysis_file_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';

/// 시험용 종료 사유 읽기 (고정 값)
class _FixedExitReader implements PreviousProcessExitReader {
  _FixedExitReader(this.exit);

  final PreviousProcessExit exit;

  @override
  Future<PreviousProcessExit> read() async => exit;
}

/// 시험용 iOS 진단 읽기: 읽을 때마다 diagnostics 현재 값 반환
class _FakeIosDiagnosticsReader implements IosExitDiagnosticsReader {
  Map<Object?, Object?>? diagnostics;
  int startCount = 0;

  @override
  Future<void> start() async => startCount++;

  @override
  Future<Map<Object?, Object?>?> read() async => diagnostics;
}

void main() {
  testRows('iOS 직전 종료 추정 (#224): 규칙 표, 늦게 온 크래시 진단 반영, Android 모양 불변', <
    String,
    FutureOr<void> Function()
  >{
    '추정 규칙 표: 버전 변경 > 크래시 진단 > 포그라운드 분석 중 > 백그라운드·비활성·정상 종료': () {
      // (버전 바뀜, 크래시 진단, 마지막 상태, 분석 중, 사유, 추정)
      for (final (
            bool isAppVersionChanged,
            bool hasCrashDiagnostic,
            IosLifecycleState? state,
            bool hasAnalyzingMarker,
            IosPreviousExitReason reason,
            bool isEstimated,
          )
          in <
            (bool, bool, IosLifecycleState?, bool, IosPreviousExitReason, bool)
          >[
            (
              true,
              true,
              IosLifecycleState.foreground,
              true,
              IosPreviousExitReason.packageUpdated,
              false,
            ),
            (
              false,
              true,
              IosLifecycleState.background,
              false,
              IosPreviousExitReason.crash,
              false,
            ),
            (
              false,
              false,
              IosLifecycleState.foreground,
              true,
              IosPreviousExitReason.lowMemoryLikely,
              true,
            ),
            (
              false,
              false,
              IosLifecycleState.foreground,
              false,
              IosPreviousExitReason.unknown,
              false,
            ),
            (
              false,
              false,
              IosLifecycleState.background,
              true,
              IosPreviousExitReason.systemOrUser,
              true,
            ),
            (
              false,
              false,
              IosLifecycleState.inactive,
              true,
              IosPreviousExitReason.systemOrUser,
              true,
            ),
            (
              false,
              false,
              IosLifecycleState.terminated,
              false,
              IosPreviousExitReason.systemOrUser,
              true,
            ),
            (false, false, null, true, IosPreviousExitReason.unknown, false),
          ]) {
        expect(
          IosPreviousExitEstimator.estimateReason(
            isAppVersionChanged: isAppVersionChanged,
            hasCrashDiagnostic: hasCrashDiagnostic,
            lastLifecycleState: state,
            hasAnalyzingMarker: hasAnalyzingMarker,
          ),
          (reason: reason, isEstimated: isEstimated),
          reason:
              'version=$isAppVersionChanged crash=$hasCrashDiagnostic'
              ' state=${state?.name} analyzing=$hasAnalyzingMarker',
        );
      }
    },
    '보고: 시작 때 추정(lowMemoryLikely) > 보내기 직전 다시 읽어 늦게 온 크래시 진단 반영, 진단 없는 Android 는 기존 4개 키':
        () async {
          final Directory supportDirectory = await Directory.systemTemp
              .createTemp('ios_exit_test');
          try {
            Future<Directory> resolveSupportDirectory() async =>
                supportDirectory;
            PreviousProcessReport createReport(
              IosExitDiagnosticsReader? iosReader,
            ) => PreviousProcessReport(
              exitReader: _FixedExitReader(PreviousProcessExit.unknown),
              logStore: AppLogFileStore(
                resolveSupportDirectory: resolveSupportDirectory,
              ),
              lastAnalysisStore: LastAnalysisFileStore(
                resolveSupportDirectory: resolveSupportDirectory,
              ),
              iosDiagnosticsReader: iosReader,
            );

            final _FakeIosDiagnosticsReader iosReader =
                _FakeIosDiagnosticsReader()
                  ..diagnostics = <Object?, Object?>{
                    'lastLifecycleState': 'foreground',
                    'lastLifecycleChangedAtMs': 1796290477000,
                    'hasAnalyzingMarker': true,
                    'appExitMetric': <Object?, Object?>{
                      'foreground.memoryResourceLimit': 2,
                    },
                  };
            final PreviousProcessReport iosReport = createReport(iosReader);
            await iosReport.load();
            expect(iosReader.startCount, 1);
            Map<String, Object?> previousProcess = iosReport.toJson();
            expect(previousProcess['exitReason'], 'lowMemoryLikely');
            expect(previousProcess['isEstimated'], isTrue);
            expect(previousProcess['hasAnalyzingMarker'], isTrue);
            expect(previousProcess['appExitMetric'], <Object?, Object?>{
              'foreground.memoryResourceLimit': 2,
            });

            // MetricKit 크래시 진단이 시작 뒤 도착
            iosReader.diagnostics = <Object?, Object?>{
              ...iosReader.diagnostics!,
              'metricKitCrash': <Object?, Object?>{
                'signal': 11,
                'exceptionType': 1,
                'crashedAtMs': 1796290478000,
              },
            };
            await iosReport.refreshIosDiagnostics();
            previousProcess = iosReport.toJson();
            expect(previousProcess['exitReason'], 'crash');
            expect(previousProcess['isEstimated'], isFalse);
            expect(
              previousProcess['exitedAt'],
              DateTime.fromMillisecondsSinceEpoch(
                1796290478000,
              ).toIso8601String(),
            );
            expect(previousProcess['appLog'], isA<List<String>>());

            final PreviousProcessReport androidReport = createReport(null);
            await androidReport.load();
            expect(androidReport.toJson().keys, <String>[
              'exitReason',
              'rawReasonCode',
              'description',
              'exitedAt',
              'appLog',
              'lastAnalysis',
            ]);
          } finally {
            await supportDirectory.delete(recursive: true);
          }
        },
  });
}
