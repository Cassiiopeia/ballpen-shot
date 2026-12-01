import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:video_player/video_player.dart';

void main() => runApp(const BallpenShot());

class BallpenShot extends StatelessWidget {
  const BallpenShot({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '볼펜샷',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xffbbf777),
        scaffoldBackgroundColor: const Color(0xff111710),
      ),
      home: const ShotEditor(),
    );
  }
}

enum Pen { ballpoint, marker, neon }

class ShotPoint {
  const ShotPoint(this.time, this.position);

  final Duration time;
  final Offset position;
}

class ShotEditor extends StatefulWidget {
  const ShotEditor({super.key});

  @override
  State<ShotEditor> createState() => _ShotEditorState();
}

class _ShotEditorState extends State<ShotEditor> {
  static const colors = [
    Color(0xffd0ff70),
    Color(0xffff916e),
    Color(0xff60deff),
    Color(0xffff94de),
    Colors.white,
  ];
  static const frameStep = Duration(milliseconds: 33);

  VideoPlayerController? video;
  final points = <ShotPoint>[];
  final history = <List<ShotPoint>>[];
  Pen pen = Pen.ballpoint;
  Color color = colors.first;
  double width = 4;
  bool loading = false;
  bool showFull = false;
  String? error;

  Future<void> openVideo() async {
    setState(() {
      loading = true;
      error = null;
    });
    VideoPlayerController? candidate;
    try {
      final file = await FilePicker.pickFile(type: FileType.video);
      if (file == null || !mounted) return;
      candidate = kIsWeb
          ? VideoPlayerController.networkUrl(file.uri)
          : VideoPlayerController.file(File(file.path!));
      await candidate.initialize();
      if (!mounted) return;
      final previous = video;
      setState(() {
        video = candidate;
        points.clear();
        history.clear();
      });
      candidate = null;
      await previous?.dispose();
    } catch (_) {
      if (mounted) {
        setState(() => error = '영상을 열 수 없어요. 다른 MP4 영상으로 다시 시도해 주세요.');
      }
    } finally {
      await candidate?.dispose();
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> seek(VideoPlayerController player, Duration target) async {
    await player.pause();
    await player.seekTo(
      Duration(
        milliseconds: target.inMilliseconds.clamp(
          0,
          player.value.duration.inMilliseconds,
        ),
      ),
    );
  }

  void mark(Offset position, Size viewport, Duration time) {
    setState(() {
      history.add(List.of(points));
      // 같은 시점에 다시 찍으면 이전 점을 바꿔 궤적을 보정한다.
      points.removeWhere((point) => point.time == time);
      points.add(
        ShotPoint(
          time,
          Offset(position.dx / viewport.width, position.dy / viewport.height),
        ),
      );
      points.sort((a, b) => a.time.compareTo(b.time));
    });
  }

  @override
  void dispose() {
    video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = video;
    return Scaffold(
      appBar: AppBar(
        title: const Text('볼펜샷'),
        actions: [
          if (player != null)
            IconButton(
              onPressed: loading ? null : openVideo,
              tooltip: '다른 영상 열기',
              icon: const Icon(Icons.video_file_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: player == null
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.stretch,
                children: [
                  if (player == null) ...[
                    const Icon(
                      Icons.golf_course,
                      size: 72,
                      color: Color(0xffbbf777),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      '골프공 궤적 편집',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 12),
                    const Text('스윙 영상을 열고 공이 지나가는 자리를 찍어 보세요.'),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: loading ? null : openVideo,
                      icon: const Icon(Icons.video_file_outlined),
                      label: const Text('영상 열기'),
                    ),
                  ] else ...[
                    editor(player),
                    const SizedBox(height: 20),
                    Text(
                      '펜 고르기',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (option, label) in [
                          (Pen.ballpoint, '볼펜'),
                          (Pen.marker, '형광펜'),
                          (Pen.neon, '네온펜'),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: pen == option,
                            onSelected: (_) => setState(() => pen = option),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      children: [
                        for (final (i, swatch) in colors.indexed)
                          IconButton(
                            tooltip: ['연두', '주황', '하늘', '분홍', '흰색'][i],
                            isSelected: color == swatch,
                            onPressed: () => setState(() => color = swatch),
                            icon: Icon(
                              color == swatch
                                  ? Icons.check_circle
                                  : Icons.circle,
                              color: swatch,
                            ),
                          ),
                      ],
                    ),
                    Row(
                      children: [
                        const Text('굵기'),
                        Expanded(
                          child: Slider(
                            value: width,
                            min: 1,
                            max: 12,
                            divisions: 11,
                            label: width.round().toString(),
                            onChanged: (value) => setState(() => width = value),
                          ),
                        ),
                        Text(width.round().toString()),
                      ],
                    ),
                  ],
                  if (loading) const LinearProgressIndicator(),
                  if (error case final message?)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        message,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget editor(VideoPlayerController player) {
    return ValueListenableBuilder(
      valueListenable: player,
      builder: (context, state, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 470),
                child: AspectRatio(
                  aspectRatio: state.aspectRatio,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            VideoPlayer(player),
                            // 웹의 HTML 영상 위에서도 캔버스가 클릭을 받도록 한다.
                            PointerInterceptor(
                              intercepting: kIsWeb,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTapUp: state.isPlaying
                                    ? null
                                    : (event) => mark(
                                        event.localPosition,
                                        constraints.biggest,
                                        state.position,
                                      ),
                                child: CustomPaint(
                                  painter: TrailPainter(
                                    List.of(points),
                                    state.position,
                                    showFull,
                                    !state.isPlaying,
                                    color,
                                    width,
                                    pen,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            Slider(
              value: state.position.inMilliseconds.toDouble().clamp(
                0,
                state.duration.inMilliseconds.toDouble(),
              ),
              max: state.duration.inMilliseconds.toDouble().clamp(
                1,
                double.infinity,
              ),
              onChanged: (value) =>
                  seek(player, Duration(milliseconds: value.round())),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                IconButton(
                  tooltip: '이전으로 약 33ms',
                  onPressed: () => seek(player, state.position - frameStep),
                  icon: const Icon(Icons.skip_previous),
                ),
                IconButton.filled(
                  tooltip: state.isPlaying ? '일시정지' : '재생',
                  onPressed: () async {
                    if (state.isPlaying) {
                      await player.pause();
                    } else {
                      if (state.isCompleted) await player.seekTo(Duration.zero);
                      await player.play();
                    }
                  },
                  icon: Icon(state.isPlaying ? Icons.pause : Icons.play_arrow),
                ),
                IconButton(
                  tooltip: '다음으로 약 33ms',
                  onPressed: () => seek(player, state.position + frameStep),
                  icon: const Icon(Icons.skip_next),
                ),
                IconButton(
                  tooltip: '마지막 편집 취소',
                  onPressed: history.isEmpty
                      ? null
                      : () => setState(() {
                          points
                            ..clear()
                            ..addAll(history.removeLast());
                        }),
                  icon: const Icon(Icons.undo),
                ),
                FilterChip(
                  label: const Text('전체 궤적'),
                  selected: showFull,
                  onSelected: (value) => setState(() => showFull = value),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '정지한 상태에서 공 위치를 찍으세요. · 찍은 점 ${points.length}개',
              textAlign: TextAlign.center,
            ),
          ],
        );
      },
    );
  }
}

class TrailPainter extends CustomPainter {
  TrailPainter(
    this.points,
    this.time,
    this.showFull,
    this.editing,
    this.color,
    this.width,
    this.pen,
  );

  final List<ShotPoint> points;
  final Duration time;
  final bool showFull;
  final bool editing;
  final Color color;
  final double width;
  final Pen pen;

  @override
  void paint(Canvas canvas, Size size) {
    Offset project(Offset p) => Offset(p.dx * size.width, p.dy * size.height);

    final visible = <Offset>[];
    ShotPoint? previous;
    for (final point in points) {
      if (!showFull && point.time > time) {
        if (previous != null && time > previous.time) {
          // 재생 중에는 다음 점으로 이어지는 선을 영상 시각에 맞춰 조금씩 그린다.
          final fraction =
              (time - previous.time).inMicroseconds /
              (point.time - previous.time).inMicroseconds;
          visible.add(
            project(Offset.lerp(previous.position, point.position, fraction)!),
          );
        }
        break;
      }
      visible.add(project(point.position));
      previous = point;
    }
    if (visible.isEmpty) return;

    final path = Path()..moveTo(visible.first.dx, visible.first.dy);
    for (final point in visible.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width;
    if (pen == Pen.neon) {
      canvas.drawPath(
        path,
        stroke
          ..strokeWidth = width * 2
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, width),
      );
      stroke
        ..maskFilter = null
        ..strokeWidth = width
        ..color = Color.lerp(color, Colors.white, .4)!;
    } else if (pen == Pen.marker) {
      stroke
        ..color = color.withValues(alpha: .58)
        ..strokeWidth = width * 1.7;
    }
    canvas.drawPath(path, stroke);
    if (editing || visible.length == 1) {
      canvas.drawCircle(
        visible.last,
        width.clamp(3, 6),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(TrailPainter oldDelegate) =>
      !listEquals(points, oldDelegate.points) ||
      time != oldDelegate.time ||
      showFull != oldDelegate.showFull ||
      editing != oldDelegate.editing ||
      color != oldDelegate.color ||
      width != oldDelegate.width ||
      pen != oldDelegate.pen;
}
