import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/flying_ball_painter.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/intro_drive_path.dart';
import 'package:ballpen_shot/features/intro/presentation/widgets/line_sheen_painter.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_curve.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/trajectory/presentation/trajectory_painter.dart';
import 'package:ballpen_shot/presentation/design/components/bs_drive_scene.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';

/// 첫 실행 장면: 티샷 영상 위에 고른 선이 공을 따라 그려짐
/// 선 모양이 바뀌면 화면의 선이 그 자리에서 바뀌고 빛이 한 번 지나감, 가만히 두면 주기마다 반복
class IntroShotScene extends StatefulWidget {
  const IntroShotScene({
    super.key,
    required this.style,
    required this.description,
    required this.liftFraction,
    required this.lineEndHeight,
  });

  final TrajectoryStyle style;
  // 화면을 읽어 주는 기능용 설명
  final String description;
  // 선 고르기 쪽에서 장면을 올리는 정도
  final double liftFraction;
  // 선이 사라지는 높이 (아래 글 시작)
  final double lineEndHeight;

  @override
  State<IntroShotScene> createState() => _IntroShotSceneState();
}

class _IntroShotSceneState extends State<IntroShotScene>
    with SingleTickerProviderStateMixin {
  static const String _logTag = 'intro scene';

  // 완성된 선 위를 지나가는 빛의 주기
  late final AnimationController _sheen;
  IntroDrivePath? _path;
  // 영상이 끝나 선이 완성된 상태
  bool _isSettled = false;

  @override
  void initState() {
    super.initState();
    // 영상 전에 닫혀도 dispose 에서 새로 만들지 않게 미리 생성
    _sheen = AnimationController(
      vsync: this,
      duration: BsMotion.linePreviewPeriod,
    );
    unawaited(_loadPath());
  }

  Future<void> _loadPath() async {
    try {
      final IntroDrivePath path = await IntroDrivePath.load();
      if (mounted) setState(() => _path = path);
    } catch (error) {
      AppLogger.warning(_logTag, 'line path load failed', error: error);
    }
  }

  @override
  void didUpdateWidget(IntroShotScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 완성 뒤에 바꾸면 빛을 바로 다시 보냄
    if (oldWidget.style != widget.style && _isSettled) _startSheen();
  }

  void _onFinished() {
    setState(() => _isSettled = true);
    _startSheen();
  }

  void _startSheen() {
    if (BsMotion.isReduced(context)) {
      _sheen.reset();
      return;
    }
    _sheen
      ..value = 0
      ..repeat();
  }

  @override
  void dispose() {
    _sheen.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BsDriveScene(
    description: widget.description,
    liftFraction: widget.liftFraction,
    onFinished: _onFinished,
    overlayBuilder: _buildLine,
    overlayEndHeight: widget.lineEndHeight,
  );

  Widget _buildLine(BuildContext context, Duration position) {
    final IntroDrivePath? path = _path;
    final ({
      TrajectoryCurve curve,
      Offset? ball,
      double ballRadius,
      bool isLanded,
    })?
    shot = path?.at(position);
    if (path == null || shot == null) return const SizedBox.shrink();
    final Duration end = shot.curve.endTime;
    final Offset? ball = shot.ball;
    return CustomPaint(
      painter: TrajectoryPainter(
        curve: shot.curve,
        style: widget.style,
        readPosition: () => end,
        isFullPathVisible: false,
        isLandingEnd: shot.isLanded,
        repaint: _sheen,
      ),
      foregroundPainter: _isSettled
          ? LineSheenPainter(curve: path.settledCurve, cycle: _sheen)
          : null,
      child: ball == null
          ? const SizedBox.expand()
          : CustomPaint(
              size: Size.infinite,
              painter: FlyingBallPainter(
                position: ball,
                radiusFraction: shot.ballRadius,
              ),
            ),
    );
  }
}
