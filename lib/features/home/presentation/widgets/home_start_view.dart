import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/app_brand.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_trajectory_hero.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 시작 화면: 위쪽 분석 현황 + 앱 소개 그림·이름·한 줄 소개 + 하단 주 버튼 (샷이 없을 때, 웹)
class HomeStartView extends StatelessWidget {
  const HomeStartView({
    super.key,
    required this.queuePanel,
    required this.pickVideoAction,
    this.topTrailing = const SizedBox.shrink(),
  });

  // 분석 대기열이 비면 높이 0
  final Widget queuePanel;
  final Widget pickVideoAction;
  // 오른쪽 위 모서리 (설정 진입 버튼 등)
  final Widget topTrailing;

  static const String _introduction = '스윙 영상 위에 공 궤적을 그려요';
  static const double _maximumContentWidth = 420;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Stack(
        children: <Widget>[
          _buildContent(),
          Positioned(
            top: BsSpacing.sm,
            right: BsSpacing.screenEdge,
            child: topTrailing,
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maximumContentWidth),
        child: Column(
          children: <Widget>[
            queuePanel,
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(BsSpacing.screenEdge),
                child: Column(
                  children: <Widget>[
                    Expanded(child: Center(child: _buildIntroduction())),
                    const SizedBox(height: BsSpacing.lg),
                    pickVideoAction,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 소개 묶음: 그림 + 큰 이름 + 한 줄 소개 (버튼 위 영역 가운데, 낮은 화면에서는 그림이 줄어듦)
  Widget _buildIntroduction() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Flexible(child: HomeTrajectoryHero()),
        const SizedBox(height: BsSpacing.xxl),
        const Text(
          AppBrand.displayName,
          textAlign: TextAlign.center,
          style: BsTypography.display,
        ),
        const SizedBox(height: BsSpacing.sm),
        Text(
          _introduction,
          textAlign: TextAlign.center,
          style: BsTypography.body.copyWith(color: BsColors.textSecondary),
        ),
      ],
    );
  }
}
