import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/features/library/application/shot_repository.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 메모리 저장소: 파일 없이 색인·분석 판단값만 보관 (테스트, 저장할 수 없는 웹)
class MemoryShotRepository implements ShotRepository {
  MemoryShotRepository({
    ShotLibraryIndex initialIndex = ShotLibraryIndex.empty,
    DateTime Function() readNow = DateTime.now,
  }) : _index = initialIndex,
       _readNow = readNow;

  static const String _shotIdPrefix = 'memory_shot';

  final DateTime Function() _readNow;
  ShotLibraryIndex _index;
  int _createdShotCount = 0;
  final Map<String, Map<String, Object?>> _judgementJsonByShotId =
      <String, Map<String, Object?>>{};

  @override
  String? get storageRootPath => null;

  @override
  Future<ShotLibraryIndex> loadIndex() async => _index;

  @override
  Future<ShotLibraryIndex> createShot({
    required String sourceVideoPath,
    required double videoAspectRatio,
    required ShotContent content,
    ShotAnalysis? analysis,
    bool isDailyAnalysisUncounted = false,
    AnalysisRange? clearedAnalysisRange,
  }) async {
    final DateTime now = _readNow();
    _createdShotCount++;
    final Shot shot = Shot(
      id: '${_shotIdPrefix}_$_createdShotCount',
      videoRelativePath: sourceVideoPath,
      videoAspectRatio: videoAspectRatio,
      content: content,
      analysis: analysis,
      isDailyAnalysisUncounted: isDailyAnalysisUncounted,
      clearedAnalysisRange: clearedAnalysisRange,
      createdAt: now,
      updatedAt: now,
    );
    return _index = _index.withShotAdded(shot);
  }

  @override
  Future<ShotLibraryIndex> updateShot(String shotId, ShotChange change) async {
    return _index = _index.withShotReplaced(
      change(_requireShot(shotId), _readNow()),
    );
  }

  @override
  Future<ShotLibraryIndex> updateShots(
    Set<String> shotIds,
    ShotChange change,
  ) async {
    final DateTime now = _readNow();
    for (final Shot shot in _index.shots) {
      if (shotIds.contains(shot.id)) {
        _index = _index.withShotReplaced(change(shot, now));
      }
    }
    return _index;
  }

  @override
  Future<ShotLibraryIndex> setFavorite(
    String shotId, {
    required bool isFavorite,
  }) async {
    return _index = _index.withShotReplaced(
      _requireShot(shotId).copyWith(isFavorite: isFavorite),
    );
  }

  @override
  Future<ShotLibraryIndex> convertStoredVideoToSdrIfHdr(String shotId) async =>
      _index;

  @override
  Future<ShotLibraryIndex> deleteShots(Set<String> shotIds) async =>
      _index = _index.withShotsTrashed(shotIds, _readNow());

  @override
  Future<ShotLibraryIndex> restoreShots(Set<String> shotIds) async =>
      _index = _index.withShotsRestored(shotIds);

  @override
  Future<ShotLibraryIndex> purgeShots(Set<String> shotIds) async {
    _judgementJsonByShotId.removeWhere(
      (String shotId, _) => shotIds.contains(shotId),
    );
    return _index = _index.withoutTrashed(shotIds);
  }

  @override
  Future<ShotLibraryIndex> saveDefaultStyle(TrajectoryStyle style) async {
    return _index = _index.withDefaultStyle(style);
  }

  @override
  Future<void> saveAnalysisJudgement(
    String shotId,
    Map<String, Object?> judgementJson,
  ) async => _judgementJsonByShotId[shotId] = judgementJson;

  @override
  Future<Map<String, Object?>?> loadAnalysisJudgement(String shotId) async =>
      _judgementJsonByShotId[shotId];

  Shot _requireShot(String shotId) {
    final Shot? shot = _index.findShot(shotId);
    if (shot == null) throw StateError('shot not found : $shotId');
    return shot;
  }
}
