import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';
import 'package:ballpen_shot/features/library/application/shot_library_failure.dart';

/// 보관함 상태: 샷 목록(최신순), 기본 스타일, 파일 기준 폴더
@immutable
class ShotLibraryState {
  const ShotLibraryState({
    this.shots = const <Shot>[],
    this.defaultStyle,
    this.storageRootPath,
    this.lastFailure,
  });

  final List<Shot> shots;

  /// 새 영상에 쓰는 스타일 (지정한 적 없으면 null)
  final TrajectoryStyle? defaultStyle;

  /// 상대 경로의 기준 폴더 (파일이 없는 저장소는 null)
  final String? storageRootPath;

  /// 마지막 변경이 실패했으면 그 기록 (다음 변경이 성공하면 null)
  final ShotLibraryFailure? lastFailure;

  ShotLibraryState withFailure(ShotLibraryFailure failure) => ShotLibraryState(
    shots: shots,
    defaultStyle: defaultStyle,
    storageRootPath: storageRootPath,
    lastFailure: failure,
  );

  Shot? findShot(String shotId) {
    for (final Shot shot in shots) {
      if (shot.id == shotId) return shot;
    }
    return null;
  }

  /// 상대 경로 > 절대 경로 (경로나 기준 폴더가 없으면 null)
  String? resolveFilePath(String? relativePath) {
    if (relativePath == null || storageRootPath == null) return null;
    return '$storageRootPath/$relativePath';
  }
}
