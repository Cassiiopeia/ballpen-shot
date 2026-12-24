import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/config/mobile_platform.dart';
import 'package:ballpen_shot/core/process_exit/analysis_trace_file_store.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_job.dart';
import 'package:ballpen_shot/features/analysis_queue/application/analysis_queue_notifier.dart';
import 'package:ballpen_shot/features/auto_track/data/platform_memory_budget_reader.dart';
import 'package:ballpen_shot/features/auto_track/domain/device_memory_budget.dart';

/// 앱이 켜져 있는 동안 유지: 모바일에서만 진행 한 줄 기록 (그 밖은 null)
final analysisProgressLineRecorderProvider =
    Provider<AnalysisProgressLineRecorder?>((Ref ref) {
      if (!isMobilePlatform) return null;
      final MemoryBudgetReader memoryReader = PlatformMemoryBudgetReader();
      final AnalysisProgressLineRecorder recorder =
          AnalysisProgressLineRecorder(
            store: ref.read(analysisTraceFileStoreProvider),
            readJobs: () => ref.read(analysisQueueProvider),
            isImportingVideos: () =>
                ref.read(analysisQueueProvider.notifier).isStartHeld,
            readMemory: memoryReader.readMemoryBudget,
          );
      // 분석 중인 영상·단계가 바뀌면 바로 기록
      ref.listen<(int?, Object?)>(
        analysisQueueProvider.select((List<AnalysisJob> jobs) {
          final AnalysisJob? job = AnalysisProgressLineRecorder.findAnalyzing(
            jobs,
          );
          return (job?.id, job?.progress.stage);
        }),
        (_, _) => unawaited(recorder.record()),
        fireImmediately: true,
      );
      ref.onDispose(recorder.dispose);
      return recorder;
    });

/// 분석 진행 한 줄: 분석 중 몇 초마다 덮어씀, 분석 중인 영상이 없거나 앱이 정상 종료되면 지움
/// 다음 실행에 남아 있으면 분석 도중 끊긴 것, 영상 파일 이름·경로는 담지 않음
class AnalysisProgressLineRecorder {
  AnalysisProgressLineRecorder({
    required AnalysisTraceFileStore store,
    required List<AnalysisJob> Function() readJobs,
    required bool Function() isImportingVideos,
    required Future<DeviceMemoryBudget?> Function() readMemory,
  }) : _store = store,
       _readJobs = readJobs,
       _isImportingVideos = isImportingVideos,
       _readMemory = readMemory {
    _lifecycleListener = AppLifecycleListener(
      onStateChange: (AppLifecycleState state) {
        if (state == AppLifecycleState.detached) {
          _stopTimer();
          unawaited(_store.clearProgressLine());
        } else {
          unawaited(record());
        }
      },
    );
  }

  // 분석 중 덮어쓰는 간격
  static const Duration recordInterval = Duration(seconds: 5);
  static const int _bytesPerMegabyte = 1024 * 1024;

  final AnalysisTraceFileStore _store;
  final List<AnalysisJob> Function() _readJobs;
  final bool Function() _isImportingVideos;
  final Future<DeviceMemoryBudget?> Function() _readMemory;
  late final AppLifecycleListener _lifecycleListener;
  Timer? _timer;

  static AnalysisJob? findAnalyzing(List<AnalysisJob> jobs) => jobs
      .where((AnalysisJob job) => job.status == AnalysisJobStatus.analyzing)
      .firstOrNull;

  /// 분석 중이면 한 줄 쓰고 타이머 유지, 아니면 지움
  Future<void> record() async {
    if (findAnalyzing(_readJobs()) == null) {
      _stopTimer();
      await _store.clearProgressLine();
      return;
    }
    _timer ??= Timer.periodic(recordInterval, (_) => unawaited(record()));
    final DeviceMemoryBudget? memory = await _readMemory();
    // 메모리를 읽는 사이 분석이 끝났으면 쓰지 않음
    final List<AnalysisJob> jobs = _readJobs();
    final AnalysisJob? job = findAnalyzing(jobs);
    if (job == null) return;
    await _store.writeProgressLine(
      formatLine(
        jobs: jobs,
        job: job,
        recordedAt: DateTime.now(),
        appStateName: WidgetsBinding.instance.lifecycleState?.name,
        isImporting: _isImportingVideos(),
        // iOS 는 메모리 한도 판정에 쓰는 footprint, 없으면(Android) RSS
        appMemoryMegabytes:
            memory?.footprintMegabytes ??
            ProcessInfo.currentRss ~/ _bytesPerMegabyte,
        memory: memory,
      ),
    );
  }

  /// 예: at=... stage=findingBall clip=3/14 app=resumed importing=false appMemoryMb=812 availableMb=1430 thermal=1
  static String formatLine({
    required List<AnalysisJob> jobs,
    required AnalysisJob job,
    required DateTime recordedAt,
    required String? appStateName,
    required bool isImporting,
    required int appMemoryMegabytes,
    required DeviceMemoryBudget? memory,
  }) {
    final List<AnalysisJob> batch = <AnalysisJob>[
      for (final AnalysisJob other in jobs)
        if (other.batchNumber == job.batchNumber) other,
    ];
    return 'at=${recordedAt.toIso8601String()}'
        ' stage=${job.progress.stage.name}'
        ' clip=${batch.indexOf(job) + 1}/${batch.length}'
        ' app=${appStateName ?? 'unknown'}'
        ' importing=$isImporting'
        ' appMemoryMb=$appMemoryMegabytes'
        ' availableMb=${memory?.availableMegabytes ?? 'unknown'}'
        ' thermal=${memory?.thermalState ?? 'unknown'}';
  }

  void dispose() {
    _stopTimer();
    _lifecycleListener.dispose();
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }
}
