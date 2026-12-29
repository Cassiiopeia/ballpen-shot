import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/presentation/design/components/bs_ball_light_scene.dart';
import 'package:ballpen_shot/presentation/design/components/bs_rise_in.dart';

/// 빈 홈 장면: 검은 무대의 골프공 하나, 빛만 천천히 훑음 (날아가지 않음)
class HomeBallScene extends StatelessWidget {
  const HomeBallScene({super.key});

  // 화면에서 공이 너무 크지 않게 줄인 폭
  static const double _widthFraction = 0.66;

  @override
  Widget build(BuildContext context) {
    return const BsRiseIn(
      child: Center(
        child: FractionallySizedBox(
          widthFactor: _widthFraction,
          child: BsBallLightScene(),
        ),
      ),
    );
  }
}
