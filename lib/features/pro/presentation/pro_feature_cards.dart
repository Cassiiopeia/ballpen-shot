import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/entitlement/feature_access.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_effect_preview.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/pro/presentation/pro_shot_lines.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_course_backdrop.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 값이 큰 혜택을 그림으로: 분석 제한 없음, 선 모양 전부, 두께·꼬리·효과 (ProShowcase 와 같은 순서)
class ProFeatureCards extends StatelessWidget {
  const ProFeatureCards({super.key});

  static const String analysisTitle = '분석 제한 없음';
  static const String analysisSubtitle = '타구 다시 찾기도 제한 없음';
  static const String freeLimitLabel =
      '무료는 하루 ${FeatureAccess.freeDailyAnalysisCount}개';
  static const String lineStyleSubtitle = '무료는 투어 하나';
  static const String lineDetailTitle = '두께·꼬리·효과';
  static const String lineDetailSubtitle = '원하는 모양으로 바꿔 저장';

  static String formatLineStyleTitle(int count) => '선 $count종';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const _PictureCard(
          title: analysisTitle,
          subtitle: analysisSubtitle,
          child: _AnalysisPicture(),
        ),
        const SizedBox(height: BsSpacing.md),
        _PictureCard(
          title: formatLineStyleTitle(trajectoryPresets.length),
          subtitle: lineStyleSubtitle,
          child: const _LineStyleGrid(),
        ),
        const SizedBox(height: BsSpacing.md),
        const _PictureCard(
          title: lineDetailTitle,
          subtitle: lineDetailSubtitle,
          child: ProEffectPreview(),
        ),
      ],
    );
  }
}

class _PictureCard extends StatelessWidget {
  const _PictureCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BsPanel(
      padding: const EdgeInsets.all(BsSpacing.cardInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(title, style: BsTypography.sectionTitle),
          const SizedBox(height: BsSpacing.xxs),
          Text(subtitle, style: BsTypography.meta),
          const SizedBox(height: BsSpacing.md),
          child,
        ],
      ),
    );
  }
}

/// 분석한 영상이 끝없이 이어지는 줄 + 무료의 하루 칸 수
class _AnalysisPicture extends StatefulWidget {
  const _AnalysisPicture();

  @override
  State<_AnalysisPicture> createState() => _AnalysisPictureState();
}

class _AnalysisPictureState extends State<_AnalysisPicture>
    with SingleTickerProviderStateMixin {
  static const Duration _rollPeriod = Duration(seconds: 14);
  static const List<String> _presetIds = <String>[
    'neon', 'sunset', 'comet', 'meteor', 'gold_line', //
  ];

  late final AnimationController _roll = AnimationController(
    vsync: this,
    duration: _rollPeriod,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (BsMotion.isReduced(context)) {
      _roll.stop();
    } else if (!_roll.isAnimating) {
      _roll.repeat();
    }
  }

  @override
  void dispose() {
    _roll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 한 묶음 폭만큼 흐르면 처음과 같은 그림
    final double loopWidth =
        _presetIds.length * (BsSizes.proFilmWidth + BsSpacing.sm);
    final Widget film = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final String presetId in <String>[..._presetIds, ..._presetIds])
          Padding(
            padding: const EdgeInsets.only(right: BsSpacing.sm),
            child: _FilmTile(presetId: presetId),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ExcludeSemantics(
          child: SizedBox(
            height: BsSizes.proFilmHeight,
            width: double.infinity,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.centerLeft,
                maxWidth: double.infinity,
                child: AnimatedBuilder(
                  animation: _roll,
                  builder: (BuildContext context, Widget? child) =>
                      Transform.translate(
                        offset: Offset(-loopWidth * _roll.value, 0),
                        child: child,
                      ),
                  child: RepaintBoundary(child: film),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: BsSpacing.md),
        Row(
          children: <Widget>[
            for (
              int index = 0;
              index < FeatureAccess.freeDailyAnalysisCount;
              index++
            )
              const Padding(
                padding: EdgeInsets.only(right: BsSpacing.xs),
                child: _UsedSlot(),
              ),
            const SizedBox(width: BsSpacing.xs),
            const Expanded(
              child: Text(
                ProFeatureCards.freeLimitLabel,
                style: BsTypography.meta,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _FilmTile extends StatelessWidget {
  const _FilmTile({required this.presetId});

  final String presetId;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(BsRadius.sm),
      child: SizedBox(
        width: BsSizes.proFilmWidth,
        height: BsSizes.proFilmHeight,
        child: BsCourseBackdrop(
          child: CustomPaint(
            painter: TrajectoryPainter.thumbnail(
              curve: proCourseShot(
                const Size(BsSizes.proFilmWidth, BsSizes.proFilmHeight),
                landingX: 0.92,
                landingY: 0.72,
                apexHeight: 0.18,
              ),
              style: trajectoryPresets
                  .firstWhere(
                    (TrajectoryPreset preset) => preset.id == presetId,
                  )
                  .style,
            ),
          ),
        ),
      ),
    );
  }
}

class _UsedSlot extends StatelessWidget {
  const _UsedSlot();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        color: BsColors.textDisabled,
        borderRadius: BorderRadius.all(Radius.circular(BsRadius.sm)),
      ),
      child: SizedBox(width: BsSpacing.xl, height: BsSpacing.lg),
    );
  }
}

/// 프리셋 전부의 실제 모양: 4칸 격자, 무료 '투어'만 두 칸 (마지막 줄이 빈 칸 없이 참)
class _LineStyleGrid extends StatelessWidget {
  const _LineStyleGrid();

  static const int _columnCount = 4;
  static const double _gap = BsSpacing.sm;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double tileWidth =
            (constraints.maxWidth - _gap * (_columnCount - 1)) / _columnCount;
        return Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: <Widget>[
            for (final (int index, TrajectoryPreset preset)
                in trajectoryPresets.indexed)
              SizedBox(
                // 소수점 오차로 줄이 넘어가지 않게 내림
                width: (index == 0 ? tileWidth * 2 + _gap : tileWidth)
                    .floorToDouble(),
                child: _StyleTile(preset: preset),
              ),
          ],
        );
      },
    );
  }
}

class _StyleTile extends StatelessWidget {
  const _StyleTile({required this.preset});

  final TrajectoryPreset preset;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: BsColors.background,
        borderRadius: BorderRadius.all(Radius.circular(BsRadius.sm)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(BsSpacing.xs),
        child: Column(
          children: <Widget>[
            SizedBox(
              height: BsSizes.proStyleTileHeight - BsSpacing.lg,
              child: ProLineSwatch(style: preset.style),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                preset.name,
                maxLines: 1,
                style: BsTypography.caption.copyWith(
                  color: BsColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
