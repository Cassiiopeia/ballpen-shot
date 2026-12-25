import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/auto_track/application/auto_track_run.dart';
import 'package:ballpen_shot/features/auto_track/domain/ball_model_settings.dart';
import 'package:ballpen_shot/features/auto_track/domain/impact_candidate.dart';
import 'package:ballpen_shot/features/auto_track/domain/launch_direction_prior.dart';

/// 모델 비행 점이 0개인 확정 타구 (#177): 규칙 경로(발밑 영역 판정)의 발사 직후 추적 점으로 대체
/// 근접 방송 화면처럼 공이 굵은 줄로 보이면 모델이 비행 공을 못 잡음 > 같은 임팩트의 규칙 후보 점을 씀
/// 모델 타구 0개면 발밑 영역 판정 중 발사 비행이 잡힌 타구만 씀 (먼 구도처럼 공이 작아 모델이 정지 공을 못 보는 영상, #228)
/// 비행 없이 공이 사라지기만 한 규칙 타구는 버림: 스윙 없는 구간의 오검출 (#515)
/// 비행 점이 적거나 발사 방향이 틀린 규칙 타구는 후보로만: 먼 구도의 실제 타구도 걸릴 수 있어 버리지 않음
/// 대체할 타구가 없으면 규칙 분석을 돌리지 않음
/// 약한 높은 연쇄를 버린 타구는 규칙 점이 8개 이상일 때만 대체: 짧은 규칙 점은 같은 구간의 클럽·몸을 잡음 (#430)
abstract final class ModelFlightFallback {
  // 같은 임팩트로 보는 시각 차이 (프레임)
  static const int matchingFrameTolerance = 2;

  /// 확정(발밑 확인)인데 비행 점이 없는 모델 후보 > 같은 임팩트 규칙 후보의 관측 점 발사로 교체
  static Future<List<ImpactCandidate>> fillEmptyFlights({
    required List<ImpactCandidate> modelCandidates,
    required double framesPerSecond,
    required Future<List<ImpactCandidate>> Function() analyzeByRules,
  }) async {
    if (modelCandidates.isEmpty) {
      final List<ImpactCandidate> ruleCandidates = await analyzeByRules();
      final List<ImpactCandidate> launched = <ImpactCandidate>[
        for (final ImpactCandidate candidate in ruleCandidates)
          if (candidate.kind == ImpactCandidateKind.ballLaunch)
            _isDoubtfulFlight(candidate)
                ? candidate.markedDoubtfulFallback()
                : candidate,
      ];
      AppLogger.info(
        autoTrackAnalyzeLogTag,
        'model shots empty > foot region shots=${launched.length}'
        ' droppedWithoutFlight=${ruleCandidates.length - launched.length}'
        ' doubtful=${launched.where((ImpactCandidate shot) => shot.isDoubtfulFallback).length}',
      );
      return launched;
    }
    if (!modelCandidates.any(_isMissingFlightPoints)) return modelCandidates;
    final List<ImpactCandidate> ruleCandidates = await analyzeByRules();
    return <ImpactCandidate>[
      for (final ImpactCandidate candidate in modelCandidates)
        _isMissingFlightPoints(candidate)
            ? _withMatchingRuleFlight(
                candidate,
                ruleCandidates,
                framesPerSecond,
              )
            : candidate,
    ];
  }

  /// 발사 비행이 미덥지 않은지: 관측 점 수, 공 위치에서 위로 뜨는 방향
  static bool _isDoubtfulFlight(ImpactCandidate candidate) =>
      candidate.trackPoints.length <
          BallModelSettings.candidateMinimumFlightPoints ||
      !LaunchDirectionPrior.isPlausible(candidate);

  static bool _isMissingFlightPoints(ImpactCandidate candidate) =>
      candidate.isFootRegionVerified && candidate.trackPoints.isEmpty;

  /// 시각이 맞고 관측 점이 있는 규칙 후보 > 그 점으로 교체 (없으면 그대로, 결과 한 줄 기록)
  static ImpactCandidate _withMatchingRuleFlight(
    ImpactCandidate candidate,
    List<ImpactCandidate> ruleCandidates,
    double framesPerSecond,
  ) {
    final double toleranceSeconds = matchingFrameTolerance / framesPerSecond;
    final int minimumPointCount = candidate.isModelFlightDiscarded
        ? BallModelSettings.candidateMinimumFlightPoints
        : 1;
    ImpactCandidate? matched;
    for (final ImpactCandidate rule in ruleCandidates) {
      if (rule.trackPoints.length >= minimumPointCount &&
          (rule.timeSeconds - candidate.timeSeconds).abs() <=
              toleranceSeconds) {
        matched = rule;
        break;
      }
    }
    AppLogger.info(
      autoTrackAnalyzeLogTag,
      'model flight empty : t=${candidate.timeSeconds.toStringAsFixed(2)}s'
      ' > rule launch points=${matched?.trackPoints.length ?? 0}',
    );
    return matched == null
        ? candidate
        : candidate.withObservedFlightPoints(matched.trackPoints);
  }
}
