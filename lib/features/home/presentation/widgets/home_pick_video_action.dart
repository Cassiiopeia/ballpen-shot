import 'package:flutter/material.dart';

import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_pill_button.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_colors.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';
import 'package:ballpen_shot/presentation/design/components/bs_progress_spinner.dart';

/// 영상 고르기 주 버튼 자리: 열기 실패 한 줄 + 버튼 (여는 중에는 진행 표시)
class HomePickVideoAction extends StatelessWidget {
  const HomePickVideoAction({
    super.key,
    required this.isOpeningVideo,
    required this.hasOpenFailed,
    required this.onPressed,
    this.isFloating = false,
  });

  final bool isOpeningVideo;
  final bool hasOpenFailed;
  final VoidCallback onPressed;

  // 격자 위에 떠 있는 자리: 오류 글이 묻히지 않게 단색 패널에 담음
  final bool isFloating;

  static const String _pickVideoLabel = '영상 고르기';
  static const String _openingMessage = '영상 여는 중';
  static const String _openFailedMessage = '영상을 열 수 없어요. 다른 영상을 골라 주세요.';

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[_buildOpenFailedMessage(), _buildPickVideoButton()],
    );
  }

  Widget _buildOpenFailedMessage() {
    final Widget message = Text(
      _openFailedMessage,
      textAlign: TextAlign.center,
      style: BsTypography.label.copyWith(color: BsColors.danger),
    );
    return BsAnimatedSize(
      child: hasOpenFailed
          ? Padding(
              padding: const EdgeInsets.only(
                bottom: BsSpacing.floatingStackGap,
              ),
              child: isFloating
                  ? BsPanel(
                      padding: const EdgeInsets.symmetric(
                        horizontal: BsSpacing.lg,
                        vertical: BsSpacing.md,
                      ),
                      child: message,
                    )
                  : message,
            )
          : const SizedBox(width: double.infinity),
    );
  }

  /// 주 버튼 자리: 열기 중에는 진행 표시로 교체
  Widget _buildPickVideoButton() {
    return SizedBox(
      height: BsSizes.floatingBarHeight,
      child: AnimatedSwitcher(
        duration: BsMotion.fast,
        child: isOpeningVideo
            ? const Row(
                key: ValueKey<String>('openingVideo'),
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  BsProgressSpinner(),
                  SizedBox(width: BsSpacing.sm),
                  Text(_openingMessage, style: BsTypography.label),
                ],
              )
            : BsPillButton(
                label: _pickVideoLabel,
                icon: Icons.video_library_rounded,
                isPrimary: true,
                isExpanded: true,
                onPressed: onPressed,
              ),
      ),
    );
  }
}
