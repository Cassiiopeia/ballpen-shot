import 'dart:io';

import 'package:ballpen_shot/core/process_exit/ios_exit_diagnostics_reader.dart';
import 'package:ballpen_shot/core/process_exit/previous_process_exit.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_crash.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_crash_detector.dart';
import 'package:ballpen_shot/core/process_exit/previous_run_log_store.dart';
import 'package:ballpen_shot/features/home/application/crash_report_prompt.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/table_test_runner.dart';

PreviousRunCrash _crash(
  PreviousRunCrashKind kind, {
  String fingerprint = 'crash|2026-12-18T10:00:00.000',
}) => PreviousRunCrash(
  kind: kind,
  reasonName: kind == PreviousRunCrashKind.crash ? 'crash' : 'lowMemory',
  fingerprint: fingerprint,
);

/// 세 번째 읽기부터 크래시 진단이 있는 진단 채널
class _LateCrashDiagnosticsReader implements IosExitDiagnosticsReader {
  int _readCount = 0;

  @override
  Future<void> start() async {}

  @override
  Future<Map<Object?, Object?>?> read() async => <Object?, Object?>{
    if (++_readCount >= 3) 'metricKitCrash': <Object?, Object?>{'signal': 6},
  };
}

void main() {
  testRows('크래시 보고 (#491): 종료 사유 판정, 보고서 글 상한, 물을 조건, 직전 로그 넘기기', <
    String,
    Future<void> Function()
  >{
    '종료 사유 표: 크래시·메모리 종료만 기록, 업데이트·사용자 종료·그 외는 null': () async {
      // (종료 사유, 기록 여부, 종류)
      for (final (String reason, PreviousRunCrashKind? kind)
          in <(String, PreviousRunCrashKind?)>[
            ('crash', PreviousRunCrashKind.crash),
            ('lowMemory', PreviousRunCrashKind.memoryKill),
            ('lowMemoryLikely', PreviousRunCrashKind.memoryKill),
            ('packageUpdated', null),
            ('userRequested', null),
            ('systemOrUser', null),
            ('unknown', null),
          ]) {
        final PreviousRunCrash? crash = PreviousRunCrashDetector.classify(
          <String, Object?>{'exitReason': reason},
          const <String>[],
        );
        expect(crash?.kind, kind, reason: reason);
      }
      final PreviousRunCrash? crashFromExit = PreviousRunCrashDetector.classify(
        PreviousProcessExit(
          reason: PreviousProcessExitReason.crash,
          exitedAt: DateTime(2026, 12, 18, 10),
          crashTrace: 'jvmUncaught\njava.lang.RuntimeException: boom',
        ).toJson(),
        const <String>['[app launch] started'],
      );
      expect(crashFromExit?.fingerprint, 'crash|2026-12-18T10:00:00.000');
      expect(crashFromExit?.crashTrace, contains('RuntimeException'));
    },
    '보고서 글: 종료 사유 + 스택 12줄 + 직전 로그 마지막 25줄': () async {
      final PreviousRunCrash crash = PreviousRunCrash(
        kind: PreviousRunCrashKind.crash,
        reasonName: 'crash',
        fingerprint: 'crash|x',
        crashTrace: List<String>.generate(40, (int i) => 'frame $i').join('\n'),
        logLines: List<String>.generate(60, (int i) => 'log line $i'),
      );
      final String text = crash.toReportText();
      expect(text, contains('reason: crash'));
      expect(text, contains('frame 11'));
      expect(text, isNot(contains('frame 12')));
      expect(text, contains('log line 59'));
      expect(text, contains('log line 35'));
      expect(text, isNot(contains('log line 34')));
    },
    '물을 조건: 크래시는 항상, 메모리 종료는 분석 중일 때만, 답한 종료는 다시 묻지 않음': () async {
      // (종류, 분석 중이었음, 답한 지문, 묻는가)
      for (final (
            PreviousRunCrashKind kind,
            bool hasAnalyzingMarker,
            String? answered,
            bool shouldAsk,
          )
          in <(PreviousRunCrashKind, bool, String?, bool)>[
            (PreviousRunCrashKind.crash, false, null, true),
            (PreviousRunCrashKind.memoryKill, true, null, true),
            (PreviousRunCrashKind.memoryKill, false, null, false),
            (
              PreviousRunCrashKind.crash,
              true,
              'crash|2026-12-18T10:00:00.000',
              false,
            ),
          ]) {
        expect(
          CrashReportPromptPolicy.shouldAsk(
            crash: _crash(kind),
            hasAnalyzingMarkerAtExit: hasAnalyzingMarker,
            answeredFingerprint: answered,
          ),
          shouldAsk,
          reason: '$kind analyzing=$hasAnalyzingMarker answered=$answered',
        );
      }
    },
    'iOS 늦은 크래시 진단: 도착할 때까지 다시 읽어 크래시로 판정': () async {
      final Directory directory = await Directory.systemTemp.createTemp(
        'previous_run_crash_detector_test',
      );
      addTearDown(() => directory.delete(recursive: true));
      final PreviousRunCrash? crash = await PreviousRunCrashDetector(
        readPreviousExit: () async => const PreviousProcessExit(
          reason: PreviousProcessExitReason.unknown,
        ),
        logStore: PreviousRunLogStore(
          resolveSupportDirectory: () async => directory,
        ),
        iosDiagnosticsReader: _LateCrashDiagnosticsReader(),
        iosDiagnosticsRereadInterval: Duration.zero,
      ).detect();
      expect(crash?.kind, PreviousRunCrashKind.crash);
    },
    '직전 로그 넘기기: 쓴 로그가 다음 실행의 직전 로그가 되고, 저장 전에 또 꺼져도 유지': () async {
      final Directory directory = await Directory.systemTemp.createTemp(
        'previous_run_log_store_test',
      );
      addTearDown(() => directory.delete(recursive: true));
      PreviousRunLogStore createStore() =>
          PreviousRunLogStore(resolveSupportDirectory: () async => directory);
      expect(await createStore().rotateAndReadPrevious(), isEmpty);
      await createStore().writeCurrent(<String>['first run', 'last line']);
      expect(await createStore().rotateAndReadPrevious(), <String>[
        'first run',
        'last line',
      ]);
      // 두 번째 실행이 저장하기 전에 꺼짐 > 세 번째 실행도 첫 실행 로그를 읽음
      expect(await createStore().rotateAndReadPrevious(), <String>[
        'first run',
        'last line',
      ]);
    },
  });
}
