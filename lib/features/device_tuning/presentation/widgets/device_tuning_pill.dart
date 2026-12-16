import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:ballpen_shot/features/auto_track/application/device_optimization_notifier.dart';
import 'package:ballpen_shot/features/device_tuning/application/device_tuning_notifier.dart';
import 'package:ballpen_shot/presentation/design/components/bs_animated_size.dart';
import 'package:ballpen_shot/presentation/design/components/bs_panel.dart';
import 'package:ballpen_shot/presentation/design/components/bs_status_mark.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_motion.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_radius.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_spacing.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_surface_style.dart';
import 'package:ballpen_shot/presentation/design/tokens/bs_typography.dart';

/// 실제로 끝낸 단계 비율, 아직 끝낸 단계가 없으면 null (도는 호)
double? toTuningProgress(DeviceOptimizationState state) =>
    state.completedStepCount > 0 && state.totalStepCount > 0
    ? state.completedStepCount / state.totalStepCount
    : null;

/// 최적화 상태 알약 (소개 장면·홈 공통): 진행 중 > "준비됐어요" 2초 > 사라짐
/// 잠깐 안에 끝나면 진행 중 모습 없이 "준비됐어요"만
class DeviceTuningPill extends ConsumerStatefulWidget {
  const DeviceTuningPill({
    super.key,
    required this.style,
    this.padding = EdgeInsets.zero,
  });

  final BsSurfaceStyle style;
  // 보일 때만 차지하는 바깥 여백
  final EdgeInsets padding;

  static const String runningLine = '이 휴대폰에 맞게 최적화하고 있어요';
  // 큰 글자에서는 글자 하나가 남지 않게 미리 두 줄로
  static const String runningLineForLargeText = '이 휴대폰에 맞게\n최적화하고 있어요';
  static const double largeTextScaleThreshold = 1.2;
  static const String doneLine = '준비됐어요';
  // 이 시간 안에 끝나면 진행 중 모습을 띄우지 않음
  static const Duration runningShowDelay = Duration(milliseconds: 600);
  static const Duration doneHold = Duration(seconds: 2);

  @override
  ConsumerState<DeviceTuningPill> createState() => _DeviceTuningPillState();
}

class _DeviceTuningPillState extends ConsumerState<DeviceTuningPill> {
  // null: 안 보임, running 또는 done 만 표시
  DeviceOptimizationStatus? _shownStatus;
  Timer? _showTimer;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    // 첫 화면이 그려진 뒤: 빌드 중에는 provider 를 바꿀 수 없음
    WidgetsBinding.instance.addPostFrameCallback((_) => _startTuning());
  }

  /// 상태 구독 > 시작 (진행 중·끝이면 그대로, 멈춤이면 이어서)
  void _startTuning() {
    if (!mounted) return;
    ref.listenManual<DeviceOptimizationStatus>(
      deviceOptimizationProvider.select(
        (DeviceOptimizationState state) => state.status,
      ),
      (_, DeviceOptimizationStatus status) => _onStatusChanged(status),
      fireImmediately: true,
    );
    unawaited(ref.read(deviceOptimizationProvider.notifier).start());
  }

  void _onStatusChanged(DeviceOptimizationStatus status) {
    switch (status) {
      // 멈춤은 사용자에게 알릴 것이 없음 (이어서 시작하면 다시 표시)
      case DeviceOptimizationStatus.notStarted:
      case DeviceOptimizationStatus.stopped:
        _cancelTimers();
        _show(null);
      case DeviceOptimizationStatus.running:
        ref.read(tuningAnnouncementProvider.notifier).markPending();
        _hideTimer?.cancel();
        if (_shownStatus == DeviceOptimizationStatus.running) return;
        _showTimer ??= Timer(DeviceTuningPill.runningShowDelay, () {
          _showTimer = null;
          _show(DeviceOptimizationStatus.running);
        });
      case DeviceOptimizationStatus.done:
        _showTimer?.cancel();
        _showTimer = null;
        if (ref.read(tuningAnnouncementProvider) == TuningAnnouncement.none ||
            _shownStatus == DeviceOptimizationStatus.done) {
          return;
        }
        _show(DeviceOptimizationStatus.done);
        _hideTimer = Timer(DeviceTuningPill.doneHold, () {
          _show(null);
          ref.read(tuningAnnouncementProvider.notifier).markAnnounced();
        });
    }
  }

  void _show(DeviceOptimizationStatus? status) {
    if (mounted) setState(() => _shownStatus = status);
  }

  void _cancelTimers() {
    _showTimer?.cancel();
    _showTimer = null;
    _hideTimer?.cancel();
  }

  @override
  void dispose() {
    _cancelTimers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final DeviceOptimizationStatus? shownStatus = _shownStatus;
    final double? progress = ref.watch(
      deviceOptimizationProvider.select(toTuningProgress),
    );
    final Duration duration = BsMotion.resolve(context, BsMotion.normal);
    // 높이·폭이 부드럽게 변해 아래 배치가 튀지 않음
    return BsAnimatedSize(
      alignment: Alignment.bottomCenter,
      // 둥근 판이 네모로 잘리지 않게 자르지 않고 페이드로 나타남
      clipBehavior: Clip.none,
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: BsMotion.curve,
        switchOutCurve: BsMotion.curve,
        child: shownStatus == null
            ? const SizedBox.shrink()
            : _buildPanel(shownStatus, progress, duration),
      ),
    );
  }

  /// 판 하나를 유지: 표시는 호 > 확인, 글은 교차 페이드, 폭은 글을 따라 변함
  Widget _buildPanel(
    DeviceOptimizationStatus status,
    double? progress,
    Duration duration,
  ) {
    final bool isDone = status == DeviceOptimizationStatus.done;
    return Padding(
      key: const ValueKey<String>('tuningPanel'),
      padding: widget.padding,
      child: BsPanel(
        style: widget.style,
        radius: BsRadius.pill,
        padding: const EdgeInsets.symmetric(
          horizontal: BsSpacing.md,
          vertical: BsSpacing.xs,
        ),
        child: Semantics(
          liveRegion: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              BsStatusMark(isDone: isDone, progress: progress),
              const SizedBox(width: BsSpacing.xs),
              Flexible(child: _buildLine(isDone, duration)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLine(bool isDone, Duration duration) {
    final bool isLargeText =
        MediaQuery.textScalerOf(context).scale(1) >
        DeviceTuningPill.largeTextScaleThreshold;
    final String line = isDone
        ? DeviceTuningPill.doneLine
        : isLargeText
        ? DeviceTuningPill.runningLineForLargeText
        : DeviceTuningPill.runningLine;
    return _SequencedLine(line: line, duration: duration);
  }
}

/// 글이 바뀔 때: 이전 글이 완전히 사라진 뒤 폭이 변하고 새 글이 나타남 (잘린 글이 보이지 않게)
class _SequencedLine extends StatefulWidget {
  const _SequencedLine({required this.line, required this.duration});

  final String line;
  final Duration duration;

  @override
  State<_SequencedLine> createState() => _SequencedLineState();
}

class _SequencedLineState extends State<_SequencedLine> {
  late String _shownLine = widget.line;
  double _opacity = 1;
  Timer? _swapTimer;

  @override
  void didUpdateWidget(_SequencedLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.line == _shownLine) return;
    _swapTimer?.cancel();
    if (widget.duration == Duration.zero) {
      setState(() => _shownLine = widget.line);
      return;
    }
    // 1단계: 이전 글 페이드 아웃 (폭은 그대로)
    setState(() => _opacity = 0);
    _swapTimer = Timer(widget.duration ~/ 2, () {
      if (!mounted) return;
      // 2단계: 글 교체(폭이 변함, 보이지 않는 동안) > 3단계: 새 글 페이드 인
      setState(() {
        _shownLine = widget.line;
        _opacity = 1;
      });
    });
  }

  @override
  void dispose() {
    _swapTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isSwapping = _opacity == 0;
    return BsAnimatedSize(
      alignment: Alignment.centerLeft,
      clipBehavior: Clip.none,
      child: AnimatedOpacity(
        duration: isSwapping ? widget.duration ~/ 2 : widget.duration,
        // 새 글은 폭이 맞춰진 뒤 나타나도록 느리게 시작
        curve: isSwapping
            ? Curves.linear
            : const Interval(0.4, 1, curve: BsMotion.curve),
        opacity: _opacity,
        child: Text(_shownLine, style: BsTypography.caption),
      ),
    );
  }
}
