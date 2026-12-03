import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_recorder.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_confidence_scorer.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';

/// 소리 단계: 소리 읽기(실패는 무음) > 타구음 후보 찾기(isolate)
abstract final class SoundAnalysisStage {
  // 소리 추출 시간 제한
  static const Duration audioTimeout = Duration(seconds: 20);
  // 진행률 중 소리 단계의 끝
  static const double soundProgressEnd = 0.05;

  /// 소리 읽기 + 타구음 후보 찾기 (실패하거나 오래 걸리면 무음으로 계속)
  static Future<SoundAnalysis> analyze(
    SwingAudioSource audioSource,
    AutoTrackRun run,
    AnalysisDiagnosticsRecorder diagnostics,
  ) async {
    run.report(AutoTrackStage.readingSound, 0);
    final AudioSamples? audio = await run.timeStage(
      'audio',
      () => _readAudioOrNull(audioSource, run),
    );
    final List<SoundTransient> soundTransients = audio == null
        ? const <SoundTransient>[]
        : await run.timeStage(
            'soundAnalysis',
            () => compute(ImpactSoundFinder.find, audio),
          );
    diagnostics.recordSound(
      hasAudio: audio != null,
      transientCount: soundTransients.length,
    );
    final bool hasMeaningfulSoundCandidate =
        ImpactConfidenceScorer.hasMeaningfulSoundCandidate(soundTransients);
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      audio == null
          ? 'sound : no audio track (video-only decision)'
          : 'sound : transients=${soundTransients.length}'
                ' meaningful=$hasMeaningfulSoundCandidate (bonus only)',
    );
    return SoundAnalysis(
      hasMeaningfulSoundCandidate: hasMeaningfulSoundCandidate,
      soundTransients: soundTransients,
    );
  }

  static Future<AudioSamples?> _readAudioOrNull(
    SwingAudioSource audioSource,
    AutoTrackRun run,
  ) async {
    try {
      return await run.guard(audioSource.readAudioSamples(), audioTimeout);
    } on AutoTrackCancelledException {
      rethrow;
    } catch (error) {
      AppLogger.warning(autoTrackAnalyzeLogTag, 'audio skipped', error: error);
      return null;
    }
  }
}

/// 소리 분석 결과: 의미 있는 타구음 후보 유무, 타구음 후보
class SoundAnalysis {
  const SoundAnalysis({
    required this.hasMeaningfulSoundCandidate,
    required this.soundTransients,
  });

  final bool hasMeaningfulSoundCandidate;
  final List<SoundTransient> soundTransients;
}
