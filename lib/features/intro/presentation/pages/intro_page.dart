import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// 소개 단계: scene 장면, questions 질문 판
enum _IntroStep { scene, questions }

class _IntroPageState extends ConsumerState<IntroPage>
    with SingleTickerProviderStateMixin {
  static const String _sceneTitle = '궤적을 그려 드려요';
  static const String _sceneLine = '스윙 영상을 고르면 공이 날아간 길을 찾아요';
  static const String _questionsTitle = '나에게 맞게';
  static const String _nextLabel = '다음';
  static const String _skipLabel = '건너뛰기';
  static const String _sceneSemanticLabel = '공이 날아가며 붉은 선이 그려지는 장면';

  // 장면이 한 번 도는 시간
  static const Duration _sceneDuration = Duration(milliseconds: 4200);
  // 거리 라벨 예시 값 (미터 기준)
  static const double _sampleDistanceMeters = 150;

  late final AnimationController _timeline = AnimationController(
    vsync: this,
    duration: _sceneDuration,
  );
  bool _hasStartedTimeline = false;
  _IntroStep _step = _IntroStep.scene;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStartedTimeline) return;
    _hasStartedTimeline = true;
    if (BsMotion.isReduced(context)) {
      _timeline.value = 1;
    } else {
      _timeline.forward();
    }
  }

  @override
  void dispose() {
    _timeline.dispose();
    super.dispose();
  }

  void _onNextPressed() {
    if (_step == _IntroStep.scene) {
      setState(() => _step = _IntroStep.questions);
      // 동작 줄이기가 아니어도 질문 단계에서는 장면이 끝난 모습이어야 함
      if (_timeline.isAnimating) {
        _timeline.animateTo(1, duration: BsMotion.slow);
      }
      return;
    }
    widget.onFinished();
  }

  /// 질문 단계의 예시 거리 라벨 (고른 단위로 바로 바뀜)
  String? _buildDistanceLabel(DistanceUnit unit) {
    if (_step != _IntroStep.questions) return null;
    final int distance = unit.fromMeters(_sampleDistanceMeters).round();
    return '$distance${ShotMarkerTexts.toUnitSymbol(unit)}';
  }

  @override
  Widget build(BuildContext context) {
    final DistanceUnit unit = ref.watch(distanceUnitProvider);
    final bool isQuestions = _step == _IntroStep.questions;
    return ColoredBox(
      color: BsColors.background,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double sceneHeight =
              constraints.maxHeight *
              (isQuestions
                  ? BsSizes.introSceneSteppedBackHeightFraction
                  : BsSizes.introSceneHeightFraction);
          return Column(
            children: <Widget>[
              AnimatedContainer(
                duration: BsMotion.resolve(context, BsMotion.slow),
                curve: BsMotion.curve,
                height: sceneHeight,
                child: _buildSceneWithSkip(unit),
              ),
              Expanded(child: _buildStepContent(isQuestions)),
            ],
          );
        },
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

  /// 아래 영역: 제목 + (한 줄 | 질문 판) + 주 버튼
  Widget _buildStepContent(bool isQuestions) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          BsSpacing.screenEdge,
          BsSpacing.xl,
          BsSpacing.screenEdge,
          BsSpacing.screenEdge,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                isQuestions ? _questionsTitle : _sceneTitle,
                textAlign: TextAlign.center,
                style: BsTypography.headline,
              ),
            ),
            const SizedBox(height: BsSpacing.md),
            Expanded(
              child: SingleChildScrollView(
                child: AnimatedSwitcher(
                  duration: BsMotion.resolve(context, BsMotion.normal),
                  child: isQuestions
                      ? const IntroSettingsSheet(key: ValueKey<String>('q'))
                      : Text(
                          _sceneLine,
                          key: ValueKey<String>('s'),
                          textAlign: TextAlign.center,
                          style: BsTypography.body.copyWith(
                            color: BsColors.textSecondary,
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: BsSpacing.lg),
            BsPillButton(
              label: isQuestions ? widget.finishLabel : _nextLabel,
              isPrimary: true,
              isExpanded: true,
              onPressed: _onNextPressed,
            ),
          ],
        ),
      ),
    );
  }
}
