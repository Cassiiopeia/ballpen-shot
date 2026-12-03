import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'architecture_test_support.dart';
import '../support/table_test_runner.dart';

// 궤적 곡선 규칙(#53): 곡선은 TrajectoryCurve(하나의 곡선 피팅) 한 곳에서만 만들고, 그리는 쪽은 그 표본만 씀

// 원시 점을 곧바로 잇는 보간(Catmull-Rom 등)을 곡선 밖에서 구현하지 않음
final RegExp _rawPointInterpolationPattern = RegExp(
  r'catmull|Catmull|cubicTo\(|quadraticBezierTo\(',
);
// 화면 그리기 코드가 찍은 점을 직접 도는 패턴
final RegExp _drawingLoopOverPointsPattern = RegExp(
  r'for\s*\(\s*(final\s+)?TrajectoryPoint\b',
);
const String _curveDirectory = 'lib/features/trajectory/domain';
const String _drawingDirectory = 'lib/features/trajectory/presentation';

// 예외: 곡선 생성 지점. 새 지점은 이유를 적고 추가
const Set<String> _curveBuilderPaths = <String>{
  // 보관된 타구의 곡선 (자동 감지 점만 이상 점 제외)
  'lib/features/trajectory/domain/ball_flight.dart',
  'lib/features/trajectory/domain/trajectory_curve.dart',
  // 자동 감지 편집 점 고르기: 그려질 곡선과 같은 곡선으로 평활 경로 이탈을 잼
  'lib/features/auto_track/application/observed_track_point_picker.dart',
  // 정적 미리보기용 고정 포물선
  'lib/features/trajectory/presentation/trajectory_painter.dart',
  // 시작 화면 장식용 고정 곡선
  'lib/features/home/presentation/widgets/home_trajectory_hero.dart',
};

/// 궤적 곡선 규칙 행
TestRows readTrajectoryCurveRules() => <String, void Function()>{
  '원시 점 보간(Catmull-Rom, 베지어 직접 연결)을 곡선 밖에서 쓰지 않음': () {
    final List<String> violations = <String>[
      for (final File file in listDartFiles('lib'))
        if (_rawPointInterpolationPattern.hasMatch(
          readCodeWithoutComments(file),
        ))
          toProjectPath(file),
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  },
  '그리기 코드는 찍은 점을 직접 돌지 않고 곡선 표본만 씀': () {
    final List<String> violations = <String>[
      for (final File file in listDartFiles(_drawingDirectory))
        if (_drawingLoopOverPointsPattern.hasMatch(
          readCodeWithoutComments(file),
        ))
          toProjectPath(file),
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  },
  'TrajectoryCurve.fromPoints는 허용된 생성 지점에서만 호출': () {
    final List<String> violations = <String>[
      for (final File file in listDartFiles('lib'))
        if (!_curveBuilderPaths.contains(toProjectPath(file)) &&
            readCodeWithoutComments(
              file,
            ).contains('TrajectoryCurve.fromPoints'))
          toProjectPath(file),
    ];
    expect(violations, isEmpty, reason: violations.join('\n'));
  },
  '곡선 피팅 파일이 곡률 상한과 접힘 방지 상수를 가짐': () {
    final String fitterSource = File(
      '$_curveDirectory/trajectory_shape_fitter.dart',
    ).readAsStringSync();
    expect(fitterSource, contains('maximumCurvature'));
    expect(fitterSource, contains('minimumSpeedRatio'));
  },
};
