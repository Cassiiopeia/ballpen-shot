import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/features/home/presentation/widgets/home_course_preview.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_library_retry.dart';
import 'package:ballpen_shot/presentation/design/components/bs_rise_in.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 시작 화면: 앱 소개 그림·이름·한 줄 소개 + 분석 카드·주 버튼 (샷이 없을 때, 웹)
class HomeStartView extends StatelessWidget {
  const HomeStartView({
    super.key,
    required this.analysisCard,
    required this.pickVideoAction,
    this.topTrailing = const SizedBox.shrink(),
    this.topLeading = const SizedBox.shrink(),
  });

  // 설정 버튼 아래 분석 카드 (볼 것이 없으면 높이 0)
  final Widget analysisCard;
  final Widget pickVideoAction;
  // 왼쪽 위 모서리 (남은 분석 표시)
  final Widget topLeading;
  // 오른쪽 위 모서리 (설정 진입 버튼 등)
  final Widget topTrailing;

  static const double _maximumContentWidth = 420;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations texts = AppLocalizations.of(context);
    return SafeArea(
      child: Stack(
        children: <Widget>[
          _buildContent(texts),
          Positioned(
            top: BsSpacing.sm,
            left: BsSpacing.screenEdge,
            child: topLeading,
          ),
          Positioned(
            top: BsSpacing.sm,
            right: BsSpacing.screenEdge,
            child: topTrailing,
          ),
        ],
      ),
    );
  }

  Widget _buildContent(AppLocalizations texts) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maximumContentWidth),
        child: Padding(
          padding: const EdgeInsets.all(BsSpacing.screenEdge),
          child: Column(
            children: <Widget>[
              // 설정 버튼 아래 분석 카드
              Padding(
                padding: const EdgeInsets.only(top: BsSizes.touchTarget),
                child: analysisCard,
              ),
              Expanded(child: Center(child: _buildIntroduction(texts))),
              const SizedBox(height: BsSpacing.lg),
              HomeLibraryRetry(child: pickVideoAction),
            ],
          ),
        ),
      ),
    );
  }

  /// 소개 묶음: 그림 + 큰 이름 + 한 줄 소개 (버튼 위 영역 가운데, 낮은 화면에서는 그림이 줄어듦)
  Widget _buildIntroduction(AppLocalizations texts) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Flexible(child: BsRiseIn(child: HomeCoursePreview())),
        const SizedBox(height: BsSpacing.xl),
        // 큰 글자에서도 이름은 한 줄 (넘치면 줄임)
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(texts.appName, maxLines: 1, style: BsTypography.display),
        ),
        const SizedBox(height: BsSpacing.sm),
        Text(
          texts.homeIntroduction,
          textAlign: TextAlign.center,
          style: BsTypography.body.copyWith(color: BsColors.textSecondary),
        ),
      ],
    );
  }
}
