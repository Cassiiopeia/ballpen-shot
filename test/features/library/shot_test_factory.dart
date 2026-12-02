import 'dart:io';
import 'dart:ui';

import 'package:ballpen_shot/features/library/application/memory_shot_repository.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_point.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_preset.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 낮게 출발해 올라가는 점 3개
const List<TrajectoryPoint> testTrajectoryPoints = <TrajectoryPoint>[
  TrajectoryPoint(
    time: Duration(milliseconds: 100),
    position: Offset(0.2, 0.8),
  ),
  TrajectoryPoint(
    time: Duration(milliseconds: 600),
    position: Offset(0.5, 0.3),
  ),
  TrajectoryPoint(
    time: Duration(milliseconds: 1200),
    position: Offset(0.8, 0.5),
  ),
];

ShotContent createTestShotContent({
  List<TrajectoryPoint> points = testTrajectoryPoints,
  TrajectoryStyle? style,
  bool isMirrored = false,
}) {
  return ShotContent(
    points: points,
    style: style ?? trajectoryPresets.first.style,
    selectedPresetId: style == null ? trajectoryPresets.first.id : null,
    isMirrored: isMirrored,
  );
}

Shot createTestShot({
  required String id,
  required DateTime createdAt,
  bool isFavorite = false,
  ShotContent? content,
  double videoAspectRatio = 9 / 16,
  ShotAnalysis? analysis,
}) {
  return Shot(
    id: id,
    videoRelativePath: 'shots/$id.mp4',
    videoAspectRatio: videoAspectRatio,
    content: content ?? createTestShotContent(),
    isFavorite: isFavorite,
    analysis: analysis,
    createdAt: createdAt,
    updatedAt: createdAt,
  );
}

/// 샷 만들기만 실패하는 저장소 (저장 공간 부족 등)
class CreateFailingShotRepository extends MemoryShotRepository {
  CreateFailingShotRepository({super.initialIndex});

  @override
  Future<ShotLibraryIndex> createShot({
    required String sourceVideoPath,
    required double videoAspectRatio,
    required ShotContent content,
    ShotAnalysis? analysis,
  }) {
    throw const FileSystemException('no space left');
  }
}
