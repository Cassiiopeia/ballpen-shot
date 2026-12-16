import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/device_tuning/presentation/widgets/device_tuning_pill.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/intro_scene.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/intro_settings_sheet.dart';
import 'package:ballpen_shot/features/shot_overlay/application/distance_unit_notifier.dart';
import 'package:ballpen_shot/features/shot_overlay/application/shot_marker_texts.dart';
import 'package:ballpen_shot/features/trajectory/domain/flight_distance.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';

/// 첫 실행 소개: 한 장면(공이 날아가 선이 남음) > 장면이 위로 물러나며 두 질문 > 마지막 버튼
/// 언제든 건너뛰기, 동작 줄이기면 장면은 마지막 모습으로 바로 보임
class IntroPage extends ConsumerStatefulWidget {
  const IntroPage({
    super.key,
    required this.finishLabel,
    required this.onFinished,
    required this.onSkipped,
  });

  // 마지막 단계 버튼 이름 (처음 실행: 영상 고르기, 다시 보기: 확인)
  final String finishLabel;
  final VoidCallback onFinished;
  final VoidCallback onSkipped;

  @override
  ConsumerState<IntroPage> createState() => _IntroPageState();
}

/// 소개 두 쪽: 0 장면 글, 1 질문 판 (손가락으로 밀어 넘김, 장면은 쪽 위치를 따라 물러남)
class _IntroPageState extends ConsumerState<IntroPage>
    with TickerProviderStateMixin {
  static const String _sceneTitle = '궤적을 그려 드려요';
  static const String _sceneLine = '스윙 영상을 고르면 공이 날아간 길을 찾아요';
  static const String _questionsTitle = '나에게 맞게';
  static const String _nextLabel = '다음';
  static const String _skipLabel = '건너뛰기';
  static const String _sceneSemanticLabel = '공이 날아가며 붉은 선이 그려지는 장면';

  // 장면이 한 번 도는 시간 (날아감 구간은 시간선의 0.22~0.62)
  static const Duration _sceneDuration = Duration(milliseconds: 4200);
  // 글·버튼이 차례로 들어오는 간격 (staggerStep 3칸)
  static final Duration _entranceGap = BsMotion.staggerStep * 3;
  static const int _entranceItemCount = 3;
  // 거리 라벨 예시 값 (미터 기준)
  static const double _sampleDistanceMeters = 150;

  late final AnimationController _timeline = AnimationController(
    vsync: this,
    duration: _sceneDuration,
  );
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: BsMotion.enter + _entranceGap * (_entranceItemCount - 1),
  );
  final PageController _pageController = PageController();
  bool _hasStartedMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStartedMotion) return;
    _hasStartedMotion = true;
    if (BsMotion.isReduced(context)) {
      _timeline.value = 1;
      _entrance.value = 1;
    } else {
      _timeline.forward();
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _timeline.dispose();
    _entrance.dispose();
    _pageController.dispose();
    super.dispose();
  }

  /// 쪽 위치 0..1 (아직 붙기 전이면 0)
  double get _pagePosition =>
      _pageController.hasClients ? (_pageController.page ?? 0) : 0;

  /// 주 버튼: 0쪽이면 다음 쪽으로 (움직이는 중에도 바로 반응), 1쪽이면 끝내기
  void _onPrimaryPressed() {
    if (_pagePosition < 0.5) {
      // 동작 줄이기: animateToPage는 0초를 받지 않아 바로 옮김
      if (BsMotion.isReduced(context)) {
        _pageController.jumpToPage(1);
      } else {
        _pageController.animateToPage(
          1,
          duration: BsMotion.slow,
          curve: BsMotion.curve,
        );
      }
      return;
    }
    widget.onFinished();
  }

  /// 질문 쪽에서만 예시 거리 라벨 (고른 단위로 바로 바뀜)
  String? _buildDistanceLabel(DistanceUnit unit) {
    if (_pagePosition < 0.5) return null;
    final int distance = unit.fromMeters(_sampleDistanceMeters).round();
    return '$distance${ShotMarkerTexts.toUnitSymbol(unit)}';
  }

  @override
  Widget build(BuildContext context) {
    final DistanceUnit unit = ref.watch(distanceUnitProvider);
    return ColoredBox(
      color: BsColors.background,
      child: AnimatedBuilder(
        animation: _pageController,
        builder: (BuildContext context, Widget? child) => LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            // 글 영역을 뺀 나머지는 모두 장면 (쪽 위치에 따라 글 영역 높이가 변함)
            // 큰 글자는 글 영역이 그만큼 자라고 장면이 줄어듦 (#506)
            final double textGrowth = math.max(
              MediaQuery.textScalerOf(context).scale(1),
              1,
            );
            final double textBlockHeight =
                (BsSizes.introSceneTextBlockHeight +
                        (BsSizes.introQuestionsBlockHeight -
                                BsSizes.introSceneTextBlockHeight) *
                            _pagePosition.clamp(0.0, 1.0)) *
                    textGrowth +
                MediaQuery.paddingOf(context).bottom;
            final double sceneHeight = math.max(
              constraints.maxHeight - textBlockHeight,
              constraints.maxHeight * BsSizes.introSceneMinimumHeightFraction,
            );
            return Column(
              children: <Widget>[
                SizedBox(height: sceneHeight, child: _buildSceneWithSkip(unit)),
                Expanded(child: _buildContent()),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSceneWithSkip(DistanceUnit unit) {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        ClipRRect(
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(BsRadius.sheet),
          ),
          child: IntroScene(
            timeline: _timeline,
            semanticLabel: _sceneSemanticLabel,
            distanceLabel: _buildDistanceLabel(unit),
          ),
        ),
        // 휴대폰 최적화 상태: 장면 가운데 위, 건너뛰기 아래 줄
        const SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.only(
                left: BsSpacing.screenEdge,
                top: BsSizes.touchTarget + BsSpacing.md,
                right: BsSpacing.screenEdge,
              ),
              child: DeviceTuningPill(style: BsSurfaceStyle.videoOverlay),
            ),
          ),
        ),
        SafeArea(
          child: Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.all(BsSpacing.sm),
              child: BsPillButton(
                label: _skipLabel,
                isCompact: true,
                isTextOnly: true,
                onPressed: widget.onSkipped,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 아래 영역: 밀어 넘기는 두 쪽 + 고정 주 버튼 (글·버튼은 차례로 들어옴)
  Widget _buildContent() {
    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: BsSizes.introContentMaxWidth,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              BsSpacing.screenEdge,
              BsSpacing.xl,
              BsSpacing.screenEdge,
              BsSpacing.screenEdge,
            ),
            child: Column(
              children: <Widget>[
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    children: <Widget>[
                      _buildScenePage(),
                      _buildQuestionsPage(),
                    ],
                  ),
                ),
                const SizedBox(height: BsSpacing.lg),
                _buildEntrance(
                  index: _entranceItemCount - 1,
                  child: AnimatedBuilder(
                    animation: _pageController,
                    builder: (BuildContext context, Widget? child) =>
                        BsPillButton(
                          label: _pagePosition < 0.5
                              ? _nextLabel
                              : widget.finishLabel,
                          isPrimary: true,
                          isExpanded: true,
                          onPressed: _onPrimaryPressed,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 장면을 더 줄일 수 없을 만큼 글이 크면 글 영역 안에서 스크롤
  Widget _buildScenePage() {
    return SingleChildScrollView(
      child: Column(
        children: <Widget>[
          _buildEntrance(index: 0, child: _buildTitle(_sceneTitle)),
          const SizedBox(height: BsSpacing.md),
          _buildEntrance(
            index: 1,
            child: Text(
              KoreanLineBreak.keepWordsWhole(_sceneLine),
              semanticsLabel: _sceneLine,
              textAlign: TextAlign.center,
              style: BsTypography.body.copyWith(color: BsColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuestionsPage() {
    return Column(
      children: <Widget>[
        _buildTitle(_questionsTitle),
        const SizedBox(height: BsSpacing.md),
        const Expanded(
          child: SingleChildScrollView(child: IntroSettingsSheet()),
        ),
      ],
    );
  }

  Widget _buildTitle(String text) => Semantics(
    header: true,
    child: Text(
      KoreanLineBreak.keepWordsWhole(text),
      semanticsLabel: text,
      textAlign: TextAlign.center,
      style: BsTypography.headline,
    ),
  );

  /// 차례로 들어오기: 순번마다 간격만큼 늦게 시작, 투명 > 보임 + 아래에서 위로 8 (design-system motion-enter)
  Widget _buildEntrance({required int index, required Widget child}) {
    final double startRatio =
        (_entranceGap * index).inMicroseconds /
        _entrance.duration!.inMicroseconds;
    final Animation<double> progress = CurvedAnimation(
      parent: _entrance,
      curve: Interval(math.min(startRatio, 1), 1, curve: BsMotion.curve),
    );
    return AnimatedBuilder(
      animation: progress,
      builder: (BuildContext context, Widget? child) => Opacity(
        opacity: progress.value,
        child: Transform.translate(
          offset: Offset(0, (1 - progress.value) * BsMotion.enterRiseDistance),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
