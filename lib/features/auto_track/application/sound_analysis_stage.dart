import 'package:ballpen_shot/features/auto_track/application/traced_compute.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/analysis_diagnostics_recorder.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/data/swing_audio_source.dart';
import 'package:ballpen_shot/features/auto_track/domain/foot_roi_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_confidence_scorer.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_sound_finder.dart';
import 'package:ballpen_shot/features/auto_track/domain/picked_impact_times.dart';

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
    // 낮은 문턱으로 한 번 찾고, 타구음 대조에는 기준 문턱 이상만 씀
    final List<SoundTransient> impactSounds = audio == null
        ? const <SoundTransient>[]
        : await run.timeStage(
            'soundAnalysis',
            () => tracedCompute(
              _findImpactSounds,
              audio,
              workName: 'impactSound',
            ),
          );
    final List<SoundTransient> soundTransients = <SoundTransient>[
      for (final SoundTransient transient in impactSounds)
        if (transient.peakRatio >= ImpactSoundFinder.minimumPeakRatio)
          transient,
    ];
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
      impactSounds: impactSounds,
      audio: audio,
    );
  }

  /// 고른 타격 순간 (#313): 소리를 읽지 않고 고른 시각 앞뒤 후보만 (무음 영상도 같은 경로)
  static SoundAnalysis pickImpact({
    required double pickedVideoSeconds,
    required double videoStartSeconds,
    required AutoTrackRun run,
    required AnalysisDiagnosticsRecorder diagnostics,
  }) {
    run.report(AutoTrackStage.readingSound, soundProgressEnd);
    final List<SoundTransient> pickedSounds =
        PickedImpactTimes.toSoundTransients(
          pickedVideoSeconds + videoStartSeconds,
        );
    diagnostics.recordSound(hasAudio: false, transientCount: 0);
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'sound : picked impact t=${pickedVideoSeconds.toStringAsFixed(2)}s'
      ' candidates=${pickedSounds.length}',
    );
    return SoundAnalysis(
      hasMeaningfulSoundCandidate: true,
      soundTransients: pickedSounds,
      impactSounds: pickedSounds,
      isPickedImpact: true,
    );
  }

  static List<SoundTransient> _findImpactSounds(AudioSamples audio) =>
      ImpactSoundFinder.findAbove(audio, FootRoiSettings.minimumSoundPeakRatio);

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

/// 소리 분석 결과: 의미 있는 타구음 후보 유무, 타구음 후보, 임팩트 시각 후보(더 낮은 문턱), 원본 표본(학습 모델 소리 점수용)
/// 고른 타격 순간이면 후보는 고른 시각 앞뒤뿐이고 표본 없음
class SoundAnalysis {
  const SoundAnalysis({
    required this.hasMeaningfulSoundCandidate,
    required this.soundTransients,
    required this.impactSounds,
    this.audio,
    this.isPickedImpact = false,
  });

  final bool hasMeaningfulSoundCandidate;
  final List<SoundTransient> soundTransients;
  final List<SoundTransient> impactSounds;
  // 무음·읽기 실패·고른 타격 순간이면 null
  final AudioSamples? audio;
  // 사용자가 고른 타격 순간 (#313): 소리 점수 대신 고정 점수, 그 창만 분석
  final bool isPickedImpact;
}
