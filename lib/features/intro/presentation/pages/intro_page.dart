import 'dart:math' as math;

import 'package:flutter/material.dart' show Material;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/core/format/korean_line_break.dart';
import 'package:ballpen_shot/features/device_tuning/presentation/widgets/device_tuning_pill.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/intro_line_picker.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/intro_settings_sheet.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/intro_shot_scene.dart';
import 'package:ballpen_shot/features/library/application/new_video_style_provider.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/locked_style_preview_provider.dart';
import 'package:ballpen_shot/presentation/design/components/bs_bottom_fade.dart';
import 'package:ballpen_shot/presentation/design/components/bs_page_swipe_area.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 첫 실행 소개: 스윙 장면과 한 줄 글 > 내 선 고르기 > 두 질문 > 마지막 버튼
/// 언제든 건너뛰기(지금 기본 선 그대로), 동작 줄이기면 장면은 완성된 선으로 바로 보임
class IntroPage extends ConsumerStatefulWidget {
  const IntroPage({
    super.key,
    required this.isReplay,
    required this.onFinished,
    required this.onSkipped,
  });

  // 설정의 다시 보기 (마지막 버튼이 영상 고르기 대신 확인)
  final bool isReplay;
  final VoidCallback onFinished;
  final VoidCallback onSkipped;

  @override
  ConsumerState<IntroPage> createState() => _IntroPageState();
}

/// 소개 세 쪽: 0 장면 글, 1 선 고르기, 2 질문 판 (손가락으로 밀어 넘김, 장면 높이는 쪽 위치를 따름)
class _IntroPageState extends ConsumerState<IntroPage>
    with SingleTickerProviderStateMixin {
  static const int _linePageIndex = 1;
  static const int _lastPageIndex = 2;

  // 글·버튼이 차례로 들어오는 간격
  static const Duration _entranceGap = BsMotion.staggerStep;
  static const int _entranceItemCount = 3;

  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration:
        BsMotion.introTextDelay +
        BsMotion.enter +
        _entranceGap * (_entranceItemCount - 1),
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

  /// 쪽 위치 0..2 (아직 붙기 전이면 0)
  double get _pagePosition =>
      _pageController.hasClients ? (_pageController.page ?? 0) : 0;

  int get _currentPageIndex => _pagePosition.round();

  /// 주 버튼: 다음 쪽으로 (움직이는 중에도 바로 반응), 마지막 쪽이면 끝내기
  void _onPrimaryPressed() {
    final int pageIndex = _currentPageIndex;
    if (pageIndex >= _lastPageIndex) {
      widget.onFinished();
      return;
    }
    _goToPage(pageIndex + 1);
  }

  void _goToPage(int pageIndex) {
    // 동작 줄이기: animateToPage는 0초를 받지 않아 바로 옮김
    if (BsMotion.isReduced(context)) {
      _pageController.jumpToPage(pageIndex);
    } else {
      _pageController.animateToPage(
        pageIndex,
        duration: BsMotion.slow,
        curve: BsMotion.curve,
      );
    }
  }

  // 선 고르기 쪽을 떠나면 잠긴 미리 보기를 끝냄
  void _onPageChanged(int pageIndex) {
    if (pageIndex != _linePageIndex) {
      ref.read(lockedStylePreviewProvider.notifier).clear();
    }
  }

  void _onSkipPressed() {
    ref.read(lockedStylePreviewProvider.notifier).clear();
    widget.onSkipped();
  }

  AppLocalizations get _texts => AppLocalizations.of(context);

  @override
  Widget build(BuildContext context) {
    // 뒤로 가기: 둘째 쪽부터는 이전 쪽, 첫 쪽에서만 화면 닫기 (#954)
    return AnimatedBuilder(
      animation: _pageController,
      builder: (BuildContext context, Widget? child) => PopScope<Object?>(
        canPop: _currentPageIndex == 0,
        onPopInvokedWithResult: (bool didPop, Object? result) {
          if (!didPop) _goToPage(_currentPageIndex - 1);
        },
        child: child!,
      ),
      child: _buildPages(),
    );
  }

  Widget _buildPages() {
    // Material: 다시 보기처럼 Scaffold 없이 띄워도 앱 글꼴을 상속 (#752)
    return Material(
      color: BsColors.renderStage,
      child: AnimatedBuilder(
        animation: _pageController,
        builder: (BuildContext context, Widget? child) => LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double sceneHeight = _toSceneHeight(context, constraints);
            // 장면은 화면 전체, 글·판은 그 아래쪽에 겹침
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                _buildScene(sceneHeight, constraints.maxHeight),
                Column(
                  children: <Widget>[
                    // 장면을 밀어도 넘어감 (선 고르기의 가로 스크롤은 아래 글 영역이라 겹치지 않음)
                    SizedBox(
                      height: sceneHeight,
                      child: BsPageSwipeArea(
                        controller: _pageController,
                        child: _buildSkipLayer(),
                      ),
                    ),
                    Expanded(child: _buildContent()),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// 장면 높이: 장면 글·질문 쪽은 글 영역을 뺀 나머지, 선 고르기 쪽은 선과 티가 보이는 높이 (쪽 위치로 이어짐)
  double _toSceneHeight(BuildContext context, BoxConstraints constraints) {
    // 큰 글자는 글 영역이 그만큼 자라고 장면이 줄어듦 (#506)
    final double textGrowth = math.max(
      MediaQuery.textScalerOf(context).scale(1),
      1,
    );
    final EdgeInsets safeArea = MediaQuery.paddingOf(context);
    final double minimumHeight =
        constraints.maxHeight * BsSizes.introSceneMinimumHeightFraction;
    double toHeight(double textBlockHeight) => math.max(
      constraints.maxHeight - textBlockHeight * textGrowth - safeArea.bottom,
      minimumHeight,
    );
    final List<double> heights = <double>[
      toHeight(BsSizes.introSceneTextBlockHeight),
      // 고르는 판이 넓게 보이게 낮은 화면에서는 비율로 제한 (건너뛰기는 하늘에 겹침)
      math.min(
        safeArea.top +
            constraints.maxWidth * BsSizes.introLineSceneHeightPerWidth,
        constraints.maxHeight * BsSizes.introLineSceneMaximumHeightFraction,
      ),
      toHeight(BsSizes.introQuestionsBlockHeight),
    ];
    final double position = _pagePosition.clamp(0.0, _lastPageIndex.toDouble());
    final int from = position.floor().clamp(0, _lastPageIndex - 1);
    return heights[from] +
        (heights[from + 1] - heights[from]) * (position - from);
  }

  // 장면의 선: 잠긴 것을 미리 보는 중이면 그 선, 아니면 새 영상이 쓸 선
  TrajectoryStyle _watchSceneStyle(WidgetRef ref) =>
      ref.watch(lockedStylePreviewProvider) ?? ref.watch(newVideoStyleProvider);

  /// 화면 전체의 티샷 장면: 선 고르기 쪽부터 위로 올라가고, 판이 놓이는 아래는 어두워짐
  Widget _buildScene(double sceneHeight, double pageHeight) {
    final double sceneShare = sceneHeight / pageHeight;
    final double panelShare = (_pagePosition / _linePageIndex).clamp(0, 1);
    final double questionsShare = (_pagePosition - _linePageIndex).clamp(0, 1);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Consumer(
          builder: (BuildContext context, WidgetRef ref, Widget? child) =>
              IntroShotScene(
                style: _watchSceneStyle(ref),
                description: _texts.introSceneDescription,
                liftFraction: BsSizes.introLineSceneLiftFraction * panelShare,
                lineEndHeight: sceneHeight,
              ),
        ),
        // 고르는 판 뒤는 어둡게 (장면 칸 아래 경계에서 이어짐)
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  BsColors.renderStage.withValues(alpha: 0),
                  BsColors.renderStage.withValues(
                    alpha: panelShare * BsColors.introPanelSceneDim,
                  ),
                ],
                stops: <double>[
                  sceneShare - BsSizes.introPanelFadeFraction,
                  sceneShare + BsSizes.introPanelFadeFraction,
                ],
              ),
            ),
          ),
        ),
        // 질문 쪽으로 갈수록 장면을 어둡게
        IgnorePointer(
          child: ColoredBox(
            color: BsColors.renderStage.withValues(
              alpha: questionsShare * BsColors.introQuestionsSceneDim,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSkipLayer() {
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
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
                label: _texts.introSkip,
                isCompact: true,
                isOnVideo: true,
                onPressed: _onSkipPressed,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// 아래 영역: 밀어 넘기는 세 쪽 + 고정 주 버튼 (글·버튼은 차례로 들어옴)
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
                    onPageChanged: _onPageChanged,
                    children: <Widget>[
                      _buildScenePage(),
                      const IntroLinePicker(),
                      _buildQuestionsPage(),
                    ],
                  ),
                ),
                const SizedBox(height: BsSpacing.lg),
                _buildEntrance(
                  index: _entranceItemCount - 1,
                  child: _buildPrimaryButton(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPrimaryButton() {
    return AnimatedBuilder(
      animation: _pageController,
      builder: (BuildContext context, Widget? child) => Consumer(
        builder: (BuildContext context, WidgetRef ref, Widget? child) =>
            BsPillButton(
              label: _toPrimaryLabel(
                isPreviewingLocked:
                    ref.watch(lockedStylePreviewProvider) != null,
              ),
              isPrimary: true,
              isExpanded: true,
              onPressed: _onPrimaryPressed,
            ),
      ),
    );
  }

  String _toPrimaryLabel({required bool isPreviewingLocked}) {
    if (_currentPageIndex >= _lastPageIndex) {
      return widget.isReplay ? _texts.introConfirm : _texts.commonPickVideo;
    }
    return isPreviewingLocked
        ? _texts.introContinueWithFreeLine
        : _texts.introNext;
  }

  // 장면을 더 줄일 수 없을 만큼 글이 크면 글 영역 안에서 스크롤
  Widget _buildScenePage() {
    return BsBottomFade(
      child: SingleChildScrollView(
        child: Column(
          children: <Widget>[
            _buildEntrance(index: 0, child: _buildTitle(_texts.introTitle)),
            const SizedBox(height: BsSpacing.md),
            _buildEntrance(
              index: 1,
              child: Text(
                KoreanLineBreak.keepWordsWhole(_texts.introLine),
                semanticsLabel: _texts.introLine,
                textAlign: TextAlign.center,
                style: BsTypography.stageBody,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 질문 묶음은 주 버튼 위에 붙임 (아래 빈칸 없음), 넘치면 스크롤
  Widget _buildQuestionsPage() {
    return Align(
      alignment: Alignment.bottomCenter,
      child: BsBottomFade(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _buildTitle(_texts.introQuestionsTitle),
              const SizedBox(height: BsSpacing.md),
              const IntroSettingsSheet(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTitle(String text) => Semantics(
    header: true,
    child: Text(
      KoreanLineBreak.keepWordsWhole(text),
      semanticsLabel: text,
      textAlign: TextAlign.center,
      style: BsTypography.stageTitle,
    ),
  );

  /// 차례로 들어오기: 순번마다 간격만큼 늦게 시작, 투명 > 보임 + 아래에서 위로 8 (design-system motion-enter)
  /// 주 버튼은 바로, 글은 공이 떠난 뒤
  Widget _buildEntrance({required int index, required Widget child}) {
    final Duration start = index == _entranceItemCount - 1
        ? Duration.zero
        : BsMotion.introTextDelay + _entranceGap * index;
    final double startRatio =
        start.inMicroseconds / _entrance.duration!.inMicroseconds;
    final Animation<double> progress = CurvedAnimation(
      parent: _entrance,
      curve: Interval(
        math.min(startRatio, 1),
        math.min(
          startRatio +
              BsMotion.enter.inMicroseconds /
                  _entrance.duration!.inMicroseconds,
          1,
        ),
        curve: BsMotion.curve,
      ),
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
