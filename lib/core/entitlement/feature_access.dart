import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';

/// 앱 등급: free 는 제한과 광고, pro 는 평생 이용권
enum AppTier { free, pro }

/// 구매 화면이 큰 그림으로 보여 주는 묶음
enum ProShowcase { analysis, lineStyle, lineDetail }

/// 비교표 항목 (글은 화면에서 고름)
enum ProFeature {
  saveAndShare,
  newAnalysis,
  refind,
  lineStyle,
  lineDetail,
  effects,
  slowMotion,
  slowSave,
  trajectoryDisplay,
  scorecard,
  joinShots,
  ads,
}

/// 비교표 값: 됨, 하루 N개, N회, 무제한, 투어, N종, 기본, 전부, 광고 있음·없음
enum ProValue {
  included,
  perDay,
  refindCount,
  unlimited,
  tourOnly,
  styleCount,
  basic,
  all,
  adsShown,
  adsNone,
}

/// 비교표 한 줄: 항목, 무료 값, PRO 값 (null: 없음), 그 항목을 실제로 여는 판단
class ProComparisonRow {
  const ProComparisonRow(
    this.feature, {
    required this.free,
    required this.pro,
    this.isOpenTo,
    this.showcase,
  });

  final ProFeature feature;
  final ProValue? free;
  final ProValue pro;
  // 화면·기능이 잠글 때 보는 값 (null: 누구나 되는 항목)
  final bool Function(FeatureAccess access)? isOpenTo;
  // null: 표의 줄, 값이 있으면 큰 그림이 대신함
  final ProShowcase? showcase;
}

/// 등급 판단 한 곳: 광고, 분석 수, 다시 찾기, 선·효과, 저장 배속·표시, 기록 카드, 이어 저장은 이 값만 봄
class FeatureAccess {
  const FeatureAccess(this.tier, {this.isProOffered = true});

  // 무료 하루 새 영상 분석 수 (기기 현지 날짜 기준)
  static const int freeDailyAnalysisCount = 3;
  // 무료 영상마다 타구 다시 찾기 수
  static const int freeRefindCount = 1;

  /// 구매 화면 비교표·큰 그림: 줄마다 실제 잠금 판단(isOpenTo)을 가짐 (잠기지 않는 항목이 표에 남지 않게)
  static const List<ProComparisonRow> comparisonRows = <ProComparisonRow>[
    ProComparisonRow(
      ProFeature.saveAndShare,
      free: ProValue.included,
      pro: ProValue.included,
    ),
    ProComparisonRow(
      ProFeature.newAnalysis,
      free: ProValue.perDay,
      pro: ProValue.unlimited,
      isOpenTo: _hasUnlimitedAnalysis,
      showcase: ProShowcase.analysis,
    ),
    ProComparisonRow(
      ProFeature.refind,
      free: ProValue.refindCount,
      pro: ProValue.unlimited,
      isOpenTo: _hasUnlimitedRefind,
      showcase: ProShowcase.analysis,
    ),
    ProComparisonRow(
      ProFeature.lineStyle,
      free: ProValue.tourOnly,
      pro: ProValue.styleCount,
      isOpenTo: _hasAllLineStyles,
      showcase: ProShowcase.lineStyle,
    ),
    ProComparisonRow(
      ProFeature.lineDetail,
      free: null,
      pro: ProValue.included,
      isOpenTo: _hasAllLineStyles,
      showcase: ProShowcase.lineDetail,
    ),
    ProComparisonRow(
      ProFeature.effects,
      free: null,
      pro: ProValue.included,
      isOpenTo: _hasAllLineStyles,
      showcase: ProShowcase.lineDetail,
    ),
    ProComparisonRow(
      ProFeature.slowMotion,
      free: null,
      pro: ProValue.included,
      isOpenTo: _canUseSlowMotion,
    ),
    ProComparisonRow(
      ProFeature.slowSave,
      free: null,
      pro: ProValue.included,
      isOpenTo: _hasAllExportChoices,
    ),
    ProComparisonRow(
      ProFeature.trajectoryDisplay,
      free: ProValue.basic,
      pro: ProValue.all,
      isOpenTo: _hasAllExportChoices,
    ),
    ProComparisonRow(
      ProFeature.scorecard,
      free: ProValue.basic,
      pro: ProValue.all,
      isOpenTo: _hasAllScorecardStyles,
    ),
    ProComparisonRow(
      ProFeature.joinShots,
      free: null,
      pro: ProValue.included,
      isOpenTo: _canJoinShots,
    ),
    ProComparisonRow(
      ProFeature.ads,
      free: ProValue.adsShown,
      pro: ProValue.adsNone,
      isOpenTo: _isAdFree,
    ),
  ];

  static bool _hasUnlimitedAnalysis(FeatureAccess access) =>
      access.toRemainingAnalyses(freeDailyAnalysisCount) == null;
  static bool _hasUnlimitedRefind(FeatureAccess access) =>
      access.canRefind(freeRefindCount);
  static bool _hasAllLineStyles(FeatureAccess access) =>
      access.hasAllLineStyles;
  static bool _canUseSlowMotion(FeatureAccess access) =>
      access.canUseSlowMotion;
  static bool _hasAllExportChoices(FeatureAccess access) =>
      access.hasAllExportChoices;
  static bool _hasAllScorecardStyles(FeatureAccess access) =>
      access.hasAllScorecardStyles;
  static bool _canJoinShots(FeatureAccess access) => access.canJoinShots;
  static bool _isAdFree(FeatureAccess access) => access.isAdFree;

  final AppTier tier;

  /// 스토어에서 PRO 를 살 수 있는지 (상품이 없다고 확인된 경우만 false)
  final bool isProOffered;

  bool get isPro => tier == AppTier.pro;

  bool get isAdFree => isPro;

  /// 제한 대상: 무료이면서 살 방법이 있을 때 (살 방법 없이 막지 않음)
  bool get isLimited => !isPro && isProOffered;

  /// 영상을 고르면 바로 분석하는지 (false면 '분석 시작'을 눌러야 시작, #1120)
  bool get canAutoStartAnalysis => !isLimited;

  /// 선 모양 19종과 두께·꼬리·효과 (false면 투어 고정, 색은 자유)
  bool get hasAllLineStyles => !isLimited;

  /// 자동 페이드 켜고 끄기: 무료도 가능 (false로 바꾸면 선 모양과 같이 잠김, #1009)
  bool get canToggleFadeOut => true;

  /// 타구 이어 저장
  bool get canJoinShots => isPro;

  /// 저장 배속·궤적 표시 방식 (false면 원래 속도·기본 표시)
  bool get hasAllExportChoices => !isLimited;

  /// 간단한 편집(소리·비율·슬로모션) 공개 여부: false면 버튼을 숨김
  /// 이미 고른 값은 공개 여부와 무관하게 저장에 반영
  static const bool isClipEditReleased = true;

  /// 원본 소리 끄기 (간단한 편집의 무료·PRO 구분은 여기 한 곳)
  bool get canMuteSound => true;

  /// 치는 순간 느리게: 저장 겹침 시각을 확인한 플랫폼만 (Android 실기기 확인 #1066)
  static bool get isSlowMotionSupported =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  bool get canUseSlowMotion => !isLimited;

  /// 저장 화면 비율 바꾸기
  bool get canChangeAspectRatio => true;

  /// 기록 카드 모양 (false면 기본 모양)
  bool get hasAllScorecardStyles => !isLimited;

  /// 오늘 분석을 시작한 새 영상 수 > 남은 새 영상 분석 수 (제한 없으면 null)
  int? toRemainingAnalyses(int analyzedTodayCount) {
    if (!isLimited) return null;
    final int remaining = freeDailyAnalysisCount - analyzedTodayCount;
    return remaining > 0 ? remaining : 0;
  }

  /// 무료는 영상마다 정한 횟수까지 (refindCount: 지금까지 다시 찾은 수)
  bool canRefind(int refindCount) =>
      !isLimited || refindCount < freeRefindCount;
}

final featureAccessProvider =
    NotifierProvider<FeatureAccessNotifier, FeatureAccess>(
      FeatureAccessNotifier.new,
    );

/// 등급 상태: 저장된 구매 결과와 스토어 상품 유무 반영, 개발자 도구 흉내는 메모리에만
class FeatureAccessNotifier extends Notifier<FeatureAccess> {
  // preferences.json: 평생 이용권 구매 확인됨
  static const String proPreferenceKey = 'isProUnlocked';

  // 개발자 도구 흉내 등급 (null: 흉내 없음), 흉내 중에는 살 수 있는 상태로 봄
  AppTier? _simulatedTier;
  AppTier _savedTier = AppTier.free;
  bool _isProductMissing = false;

  /// 저장된 등급을 다 읽은 뒤 끝남: 광고 요청과 분석 제한 판단 전에 기다림
  late final Future<void> restored = _loadSavedTier();

  @override
  FeatureAccess build() {
    restored;
    return const FeatureAccess(AppTier.free);
  }

  /// 스토어가 확인한 보유 여부 저장 (구매·복원 true, 환불 false)
  Future<void> setPurchased(bool isPurchased) async {
    await restored;
    if (!ref.mounted) return;
    _savedTier = isPurchased ? AppTier.pro : AppTier.free;
    _publish();
    try {
      await ref
          .read(appPreferenceStoreProvider)
          .writeBool(proPreferenceKey, isEnabled: isPurchased);
    } catch (error) {
      AppLogger.warning(
        'feature access',
        'save failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  /// 스토어 상품 조회 결과 (조회 실패는 부르지 않음 > 이전 값 유지)
  void setProductMissing({required bool isMissing}) {
    _isProductMissing = isMissing;
    _publish();
  }

  Future<void> _loadSavedTier() async {
    try {
      final bool isUnlocked =
          await ref
              .read(appPreferenceStoreProvider)
              .readBool(proPreferenceKey) ??
          false;
      if (!ref.mounted) return;
      _savedTier = isUnlocked ? AppTier.pro : AppTier.free;
      _publish();
    } catch (error) {
      AppLogger.warning(
        'feature access',
        'load failed : reason=${FailureReasonClassifier.classify(error).name}',
        error: error,
      );
    }
  }

  /// 개발자 도구: 등급 흉내, null이면 원래대로
  void simulate(AppTier? tier) {
    _simulatedTier = tier;
    _publish();
  }

  void _publish() => state = FeatureAccess(
    _simulatedTier ?? _savedTier,
    isProOffered: _simulatedTier != null || !_isProductMissing,
  );
}
