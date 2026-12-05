import 'analysis_accuracy_mode.dart';
import 'ball_model_settings.dart';

/// 공 찾는 방법: rules 규칙 분석(밝기·움직임), model 학습 모델
enum BallSearchMethod { rules, model }

/// 찾는 범위 (학습 모델만): aroundImpactSound 타격음 주변 창, wholeVideo 영상 전체 구간 + 타격음 창
enum BallSearchRange { aroundImpactSound, wholeVideo }

/// 디봇·연습 스윙 거르기 (학습 모델만): 공이 떠난 자리에 공이 남아 있는지 보는 길이
enum RestBallCheckLength {
  twoSeconds(BallModelSettings.fastPersistSeconds),
  twentySeconds(BallModelSettings.persistSeconds);

  const RestBallCheckLength(this.seconds);

  final double seconds;
}

/// 분석 방식 3항목: 공 찾는 방법, 찾는 범위, 디봇·연습 스윙 거르기
/// 프리셋 3개는 기존 분석과 같은 값 (가장 빠르게 규칙, 빠르게 타격음 주변 + 2초, 가장 정확하게 영상 전체 + 20초)
class AnalysisMethodSettings {
  const AnalysisMethodSettings({
    required this.searchMethod,
    required this.searchRange,
    required this.restBallCheckLength,
  });

  // 가장 빠르게: 규칙 분석 (범위·거르기는 쓰지 않음, 빠르게 값으로 채움)
  static const AnalysisMethodSettings quickest = AnalysisMethodSettings(
    searchMethod: BallSearchMethod.rules,
    searchRange: BallSearchRange.aroundImpactSound,
    restBallCheckLength: RestBallCheckLength.twoSeconds,
  );
  static const AnalysisMethodSettings fast = AnalysisMethodSettings(
    searchMethod: BallSearchMethod.model,
    searchRange: BallSearchRange.aroundImpactSound,
    restBallCheckLength: RestBallCheckLength.twoSeconds,
  );
  static const AnalysisMethodSettings best = AnalysisMethodSettings(
    searchMethod: BallSearchMethod.model,
    searchRange: BallSearchRange.wholeVideo,
    restBallCheckLength: RestBallCheckLength.twentySeconds,
  );

  final BallSearchMethod searchMethod;
  final BallSearchRange searchRange;
  final RestBallCheckLength restBallCheckLength;

  /// 프리셋 > 3항목 값
  static AnalysisMethodSettings fromPreset(AnalysisAccuracyMode mode) {
    return switch (mode) {
      AnalysisAccuracyMode.quickest => quickest,
      AnalysisAccuracyMode.fast => fast,
      AnalysisAccuracyMode.best => best,
    };
  }

  bool get isBallModelUsed => searchMethod == BallSearchMethod.model;

  bool get isWholeVideoSearched =>
      isBallModelUsed && searchRange == BallSearchRange.wholeVideo;

  /// 같은 결과를 내는 프리셋 (규칙이면 범위·거르기와 무관하게 가장 빠르게, 없으면 null = 새 조합)
  AnalysisAccuracyMode? get matchingPreset {
    if (!isBallModelUsed) return AnalysisAccuracyMode.quickest;
    for (final AnalysisAccuracyMode mode in AnalysisAccuracyMode.values) {
      if (fromPreset(mode) == this) return mode;
    }
    return null;
  }

  /// 가장 가까운 프리셋 (서버 mode 3종만 받음): 규칙 > 가장 빠르게, 영상 전체 > 가장 정확하게, 그 외 빠르게
  AnalysisAccuracyMode get closestPreset {
    if (!isBallModelUsed) return AnalysisAccuracyMode.quickest;
    return isWholeVideoSearched
        ? AnalysisAccuracyMode.best
        : AnalysisAccuracyMode.fast;
  }

  /// 결과를 가르는 값만 담은 이름 (속도 기록 키): 규칙은 `rules`, 모델은 `model-{범위}-{거르기}`
  String get resultKey => isBallModelUsed
      ? 'model-${searchRange.name}-${restBallCheckLength.name}'
      : BallSearchMethod.rules.name;

  /// 결과 키 > 3항목 값 (규칙은 가장 빠르게 값, 읽을 수 없는 키면 null)
  static AnalysisMethodSettings? fromResultKey(String resultKey) {
    if (resultKey == quickest.resultKey) return quickest;
    for (final BallSearchRange searchRange in BallSearchRange.values) {
      for (final RestBallCheckLength restBallCheckLength
          in RestBallCheckLength.values) {
        final AnalysisMethodSettings settings = AnalysisMethodSettings(
          searchMethod: BallSearchMethod.model,
          searchRange: searchRange,
          restBallCheckLength: restBallCheckLength,
        );
        if (settings.resultKey == resultKey) return settings;
      }
    }
    return null;
  }

  AnalysisMethodSettings copyWith({
    BallSearchMethod? searchMethod,
    BallSearchRange? searchRange,
    RestBallCheckLength? restBallCheckLength,
  }) {
    return AnalysisMethodSettings(
      searchMethod: searchMethod ?? this.searchMethod,
      searchRange: searchRange ?? this.searchRange,
      restBallCheckLength: restBallCheckLength ?? this.restBallCheckLength,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AnalysisMethodSettings &&
      other.searchMethod == searchMethod &&
      other.searchRange == searchRange &&
      other.restBallCheckLength == restBallCheckLength;

  @override
  int get hashCode =>
      Object.hash(searchMethod, searchRange, restBallCheckLength);
}

/// 분석 방식 선택: 프리셋 하나 또는 직접 설정 (직접 설정 값은 프리셋을 골라도 유지)
class AnalysisMethodSelection {
  const AnalysisMethodSelection({
    required this.presetMode,
    required this.customSettings,
  });

  // 고른 프리셋 (직접 설정이면 null)
  final AnalysisAccuracyMode? presetMode;
  final AnalysisMethodSettings customSettings;

  bool get isCustom => presetMode == null;

  /// 실제 분석에 쓰는 3항목 값
  AnalysisMethodSettings get effectiveSettings {
    final AnalysisAccuracyMode? mode = presetMode;
    return mode == null
        ? customSettings
        : AnalysisMethodSettings.fromPreset(mode);
  }

  /// 대표 프리셋 (현장 피드백 서버 mode): 프리셋은 그대로, 직접 설정은 가장 가까운 프리셋
  AnalysisAccuracyMode get representativeMode =>
      presetMode ?? customSettings.closestPreset;
}
