import 'dart:io';

/// 정답 표시 보조: 지정 시각 앞뒤 프레임을 한 장에 모은 시트

// 시트 격자: 5열 4행 = 20프레임 (30fps 기준 앞뒤 약 0.33초)
const int _columnCount = 5;
const int _rowCount = 4;
// 시트 한 칸의 너비 (픽셀)
const int _cellWidthPixels = 360;

/// 영상 평균 fps
Future<double> _readFramesPerSecond(String videoPath) async {
  final ProcessResult probe = await Process.run('ffprobe', <String>[
    '-v',
    'error',
    '-select_streams',
    'v:0',
    '-show_entries',
    'stream=avg_frame_rate',
    '-of',
    'csv=p=0',
    videoPath,
  ]);
  final List<String> rate = (probe.stdout as String).trim().split('/');
  return double.parse(rate[0]) / double.parse(rate[1].replaceAll(',', ''));
}

/// 중심 시각(초) > 프레임 시트 jpg 저장, 칸별 프레임 번호 안내 문장 반환
Future<String> writeFrameSheet({
  required String videoPath,
  required double centerSeconds,
  required File sheetFile,
}) async {
  final double framesPerSecond = await _readFramesPerSecond(videoPath);
  const int cellCount = _columnCount * _rowCount;
  final int centerFrame = (centerSeconds * framesPerSecond).round();
  final int firstFrame = (centerFrame - cellCount ~/ 2).clamp(0, 1 << 30);
  sheetFile.parent.createSync(recursive: true);
  final ProcessResult render = await Process.run('ffmpeg', <String>[
    '-y',
    '-loglevel',
    'error',
    '-i',
    videoPath,
    '-vf',
    'select=between(n\\,$firstFrame\\,${firstFrame + cellCount - 1}),'
        'scale=$_cellWidthPixels:-2,tile=${_columnCount}x$_rowCount',
    '-frames:v',
    '1',
    sheetFile.path,
  ]);
  if (render.exitCode != 0) {
    throw ProcessException('ffmpeg', <String>[videoPath], '${render.stderr}');
  }
  final List<String> rows = <String>[
    for (int row = 0; row < _rowCount; row++)
      '${row + 1}행 ${firstFrame + row * _columnCount}..${firstFrame + (row + 1) * _columnCount - 1}',
  ];
  return '${sheetFile.path}\n  중심 ${centerSeconds.toStringAsFixed(2)}초(프레임 $centerFrame), 왼쪽부터 ${rows.join(', ')}';
}
