import 'package:flutter/material.dart';

import 'package:ballpen_shot/features/editor/presentation/pages/editor_page.dart';
import 'package:ballpen_shot/features/home/application/swing_video_pick_result.dart';
import 'package:ballpen_shot/features/home/application/swing_video_picker.dart';
import 'package:ballpen_shot/features/home/presentation/widgets/home_trajectory_hero.dart';
import 'package:ballpen_shot/presentation/design/components/bs_fade_scale_route.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 홈 화면: 앱 소개 그림 + 영상 고르기 > 편집 화면 이동
class HomePage extends StatefulWidget {
  const HomePage({super.key, this.videoPicker = const SwingVideoPicker()});

  final SwingVideoPicker videoPicker;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const String _appName = '볼펜샷';
  static const String _introduction = '스윙 영상 위에 공 궤적을 그려요';
  static const String _pickVideoLabel = '영상 고르기';
  static const String _openFailedMessage = '영상을 열 수 없어요. 다른 영상을 골라 주세요.';
  static const double _maximumContentWidth = 420;

  bool _isOpeningVideo = false;
  bool _hasOpenFailed = false;

  /// 영상 고르기: 선택·초기화 > 성공 시 편집 화면, 실패 시 오류 한 줄
  Future<void> _onPickVideoPressed() async {
    setState(() {
      _isOpeningVideo = true;
      _hasOpenFailed = false;
    });
    final SwingVideoPickResult pickResult = await widget.videoPicker
        .pickAndOpen();
    final controller = pickResult.controller;
    if (!mounted) {
      await controller?.dispose();
      return;
    }
    setState(() {
      _isOpeningVideo = false;
      _hasOpenFailed = pickResult.status == SwingVideoPickStatus.failed;
    });
    if (controller == null) return;
    // 컨트롤러 소유권 이전 (EditorPage가 dispose)
    await Navigator.of(context).push(
      BsFadeScaleRoute<void>(
        builder: (BuildContext context) => EditorPage(controller: controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maximumContentWidth),
            child: Padding(
              padding: const EdgeInsets.all(BsSpacing.screenEdge),
              child: Column(
                children: <Widget>[
                  Expanded(child: Center(child: _buildIntroduction())),
                  const SizedBox(height: BsSpacing.lg),
                  _buildOpenFailedMessage(),
                  _buildPickVideoAction(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 소개 묶음: 그림 + 이름 + 한 줄 소개 (버튼 위 영역 가운데, 낮은 화면에서는 그림이 줄어듦)
  Widget _buildIntroduction() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Flexible(child: HomeTrajectoryHero()),
        const SizedBox(height: BsSpacing.xxl),
        const Text(_appName, style: BsTypography.title),
        const SizedBox(height: BsSpacing.sm),
        Text(
          _introduction,
          textAlign: TextAlign.center,
          style: BsTypography.body.copyWith(color: BsColors.textSecondary),
        ),
      ],
    );
  }

  Widget _buildOpenFailedMessage() {
    return AnimatedSize(
      duration: BsMotion.normal,
      curve: BsMotion.curve,
      child: _hasOpenFailed
          ? Padding(
              padding: const EdgeInsets.only(bottom: BsSpacing.md),
              child: Text(
                _openFailedMessage,
                textAlign: TextAlign.center,
                style: BsTypography.label.copyWith(color: BsColors.danger),
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }

  /// 주 버튼 자리: 열기 중에는 진행 표시로 교체
  Widget _buildPickVideoAction() {
    return SizedBox(
      height: BsSizes.pillButtonHeight,
      child: AnimatedSwitcher(
        duration: BsMotion.fast,
        child: _isOpeningVideo
            ? const SizedBox.square(
                dimension: BsSizes.icon,
                child: CircularProgressIndicator(
                  strokeWidth: BsSizes.progressStrokeWidth,
                ),
              )
            : BsPillButton(
                label: _pickVideoLabel,
                icon: Icons.video_library_rounded,
                isPrimary: true,
                onPressed: _onPickVideoPressed,
              ),
      ),
    );
  }
}
