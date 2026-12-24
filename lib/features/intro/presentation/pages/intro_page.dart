import 'dart:math' as math;

import 'package:flutter/material.dart' show Material;
import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/device_tuning/presentation/widgets/device_tuning_pill.dart';
import 'package:ballpen_shot/features/intro/application/intro_texts.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/intro_film.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/intro_settings_sheet.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';

/// 첫 실행 소개: 소개 영상과 한 줄 글 > 영상이 위로 물러나며 두 질문 > 마지막 버튼
/// 언제든 건너뛰기, 동작 줄이기면 영상은 마지막 장면으로 바로 보임
class IntroPage extends StatefulWidget {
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
  State<IntroPage> createState() => _IntroPageState();
}

/// 소개 두 쪽: 0 장면 글, 1 질문 판 (손가락으로 밀어 넘김, 장면은 쪽 위치를 따라 물러남)
class _IntroPageState extends State<IntroPage>
    with SingleTickerProviderStateMixin {
  static const String _questionsTitle = '나에게 맞게';

  // 글·버튼이 차례로 들어오는 간격 (staggerStep 3칸)
  static final Duration _entranceGap = BsMotion.staggerStep * 3;
  static const int _entranceItemCount = 3;

  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: BsMotion.enter + _entranceGap * (_entranceItemCount - 1),
  );
  final PageController _pageController = PageController();
  bool _hasStartedMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 동작 줄이기 값은 첫 화면보다 늦게 올 수 있어 바뀔 때마다 반영 (#751)
    if (BsMotion.isReduced(context)) {
      _entrance.value = 1;
    } else if (!_hasStartedMotion) {
      _entrance.forward();
    }
    _hasStartedMotion = true;
  }

  @override
  void dispose() {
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

  IntroTexts get _texts =>
      IntroTexts.of(View.of(context).platformDispatcher.locale);

  @override
  Widget build(BuildContext context) {
    // Material: 다시 보기처럼 Scaffold 없이 띄워도 앱 글꼴을 상속 (#752)
    return Material(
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
                SizedBox(height: sceneHeight, child: _buildSceneWithSkip()),
                Expanded(child: _buildContent()),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSceneWithSkip() {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        IntroFilm(description: _texts.filmDescription),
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
                label: _texts.skip,
                isCompact: true,
                isOnVideo: true,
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
                              ? _texts.next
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
          _buildEntrance(index: 0, child: _buildTitle(_texts.title)),
          const SizedBox(height: BsSpacing.md),
          _buildEntrance(
            index: 1,
            child: Text(
              KoreanLineBreak.keepWordsWhole(_texts.line),
              semanticsLabel: _texts.line,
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
