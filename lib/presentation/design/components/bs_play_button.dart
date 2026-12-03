import 'package:flutter/material.dart';

import '../tokens/bs_colors.dart';
import '../tokens/bs_glow.dart';
import '../tokens/bs_motion.dart';
import '../tokens/bs_spacing.dart';
import 'bs_glow_pulse.dart';
import 'bs_pressable.dart';

/// 재생·정지 버튼: 흰 원 + glow, 재생 중에는 2.4초 주기로 빛이 숨쉼
class BsPlayButton extends StatelessWidget {
  const BsPlayButton({
    super.key,
    required this.isPlaying,
    required this.semanticLabel,
    required this.onPressed,
  });

  final bool isPlaying;
  final String semanticLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return BsPressable(
      semanticLabel: semanticLabel,
      onPressed: onPressed,
      child: BsGlowPulse(
        period: BsMotion.breathingPeriod,
        isActive: isPlaying,
        builder: (BuildContext context, Animation<double> pulse) {
          return AnimatedBuilder(
            animation: pulse,
            builder: (BuildContext context, Widget? icon) {
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: BsColors.accent,
                  shape: BoxShape.circle,
                  boxShadow: BoxShadow.lerpList(
                    BsGlow.playButtonRest,
                    BsGlow.playButtonPeak,
                    pulse.value,
                  ),
                ),
                child: icon,
              );
            },
            child: SizedBox.square(
              dimension: BsSizes.playButton,
              child: Icon(
                isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: BsSizes.icon,
                color: BsColors.onAccent,
              ),
            ),
          );
        },
      ),
    );
  }
}
