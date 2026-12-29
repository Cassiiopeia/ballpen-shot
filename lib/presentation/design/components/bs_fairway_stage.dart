import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../tokens/bs_colors.dart';
import 'bs_illustration.dart';

/// 첫 실행의 페어웨이 무대: 배경(티) > 선 > 공, 주어진 높이에 선 꼭대기부터 티까지 보이게 배치
/// 좌표는 선 칸(390x844) 비율, 배경은 선 칸보다 넓어 줄여도 옆이 비지 않음
class BsFairwayStage extends StatelessWidget {
  const BsFairwayStage({
    super.key,
    required this.line,
    required this.ballPosition,
    required this.ballScale,
  });

  // 선 칸을 가득 채우는 선
  final Widget line;
  // 공이 떠 있는 선 위의 점 (선 칸 비율, null: 공 없음)
  final Offset? ballPosition;
  // 티에 놓인 크기 대비 배율 (멀수록 작음)
  final double ballScale;

  // 선 칸 크기와 배경 크기 (tool/intro_fairway_scene.py 렌더 1248x1688 의 절반)
  static const Size lineAreaSize = Size(390, 844);
  static const Size _sceneSize = Size(624, 844);
  // 티에 놓인 공 (배경 좌표), 선 출발점에서 공 중심까지
  static const Size _ballSize = Size(121.5, 124);
  static const Offset _ballLift = Offset(0, -38);
  // 반드시 보일 세로 구간 (선 꼭대기 > 티), 위 여백
  static const double _contentTop = 195;
  static const double _contentHeight = 405;
  static const double _topGap = 12;
  // 아래를 무대 검정으로 잇는 띠 (칸 높이 대비)
  static const double _bottomFadeFraction = 0.14;

  @override
  Widget build(BuildContext context) {
    final double safeTop = MediaQuery.paddingOf(context).top;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size size = constraints.biggest;
        final double top = safeTop + _topGap;
        // 폭에 맞추되 낮은 칸은 구간이 들어가게 줄임 (배경이 폭을 덮는 크기까지)
        final double scale = math.max(
          math.min(
            size.width / lineAreaSize.width,
            (size.height - top) / _contentHeight,
          ),
          size.width / _sceneSize.width,
        );
        final double offsetY =
            math.max(top, (size.height - _contentHeight * scale) / 2) -
            _contentTop * scale;
        return ClipRect(
          child: Stack(
            children: <Widget>[
              Positioned(
                left: (size.width - _sceneSize.width * scale) / 2,
                top: offsetY,
                width: _sceneSize.width * scale,
                height: _sceneSize.height * scale,
                child: FittedBox(child: _buildScene()),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: size.height * _bottomFadeFraction,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        BsColors.transparent,
                        BsColors.renderStage,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildScene() {
    final double lineLeft = (_sceneSize.width - lineAreaSize.width) / 2;
    final Offset? position = ballPosition;
    return SizedBox.fromSize(
      size: _sceneSize,
      child: Stack(
        children: <Widget>[
          const Positioned.fill(
            child: BsIllustration.fill(kind: BsIllustrationKind.introFairway),
          ),
          Positioned(
            left: lineLeft,
            top: 0,
            width: lineAreaSize.width,
            height: lineAreaSize.height,
            child: line,
          ),
          if (position != null)
            Positioned.fromRect(
              rect: Rect.fromCenter(
                center:
                    Offset(
                      lineLeft + position.dx * lineAreaSize.width,
                      position.dy * lineAreaSize.height,
                    ) +
                    _ballLift * ballScale,
                width: _ballSize.width * ballScale,
                height: _ballSize.height * ballScale,
              ),
              child: const BsIllustration.fill(
                kind: BsIllustrationKind.introBall,
              ),
            ),
        ],
      ),
    );
  }
}
