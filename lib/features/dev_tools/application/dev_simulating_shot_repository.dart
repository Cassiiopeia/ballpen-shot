import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/features/dev_tools/application/dev_simulation.dart';
import 'package:ballpen_shot/features/library/application/shot_repository.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 상황 흉내용 저장소 덮개: 처음 실행(빈 색인), 보관함 많음(메모리에서만 복제), 저장 실패(바꾸는 작업이 예외)
/// 흉내가 꺼져 있으면 실제 저장소 그대로 위임
class DevSimulatingShotRepository implements ShotRepository {
  const DevSimulatingShotRepository({
    required ShotRepository inner,
    required DevSimulation Function() readSimulation,
  }) : _inner = inner,
       _readSimulation = readSimulation;

  final ShotRepository _inner;
  final DevSimulation Function() _readSimulation;

  @override
  String? get storageRootPath => _inner.storageRootPath;

  @override
  Future<ShotLibraryIndex> loadIndex() async {
    final ShotLibraryIndex index = await _inner.loadIndex();
    final DevSimulation simulation = _readSimulation();
    if (simulation.isFirstRunSimulated) return ShotLibraryIndex.empty;
    return simulation.isLargeLibrarySimulated ? _multiplyShots(index) : index;
  }

  // 보관함 많음 흉내의 칸 수
  static const int _largeLibraryShotCount = 60;

  /// 있는 샷을 돌려 가며 복제 (저장 파일은 그대로, 하루씩 앞당겨 날짜 묶음도 생김)
  ShotLibraryIndex _multiplyShots(ShotLibraryIndex index) {
    if (index.shots.isEmpty) return index;
    return ShotLibraryIndex(
      defaultStyle: index.defaultStyle,
      shots: <Shot>[
        for (int number = 0; number < _largeLibraryShotCount; number++)
          _copyShot(index.shots[number % index.shots.length], number),
      ],
    );
  }

  Shot _copyShot(Shot shot, int number) => Shot(
    id: number < 1 ? shot.id : '${shot.id}_devcopy$number',
    videoRelativePath: shot.videoRelativePath,
    thumbnailRelativePath: shot.thumbnailRelativePath,
    thumbnailFrameTime: shot.thumbnailFrameTime,
    videoAspectRatio: shot.videoAspectRatio,
    videoInfo: shot.videoInfo,
    content: shot.content,
    isFavorite: shot.isFavorite,
    createdAt: shot.createdAt.subtract(Duration(days: number ~/ 6)),
    updatedAt: shot.updatedAt,
  );

  @override
  Future<ShotLibraryIndex> createShot({
    required String sourceVideoPath,
    required double videoAspectRatio,
    required ShotContent content,
    ShotAnalysis? analysis,
    bool isDailyAnalysisUncounted = false,
    AnalysisRange? clearedAnalysisRange,
  }) {
    _throwIfSaveFailureSimulated();
    return _inner.createShot(
      sourceVideoPath: sourceVideoPath,
      videoAspectRatio: videoAspectRatio,
      content: content,
      analysis: analysis,
      isDailyAnalysisUncounted: isDailyAnalysisUncounted,
      clearedAnalysisRange: clearedAnalysisRange,
    );
  }

  @override
  Future<ShotLibraryIndex> updateShot(String shotId, ShotChange change) {
    _throwIfSaveFailureSimulated();
    return _inner.updateShot(shotId, change);
  }

  @override
  Future<ShotLibraryIndex> updateShots(Set<String> shotIds, ShotChange change) {
    _throwIfSaveFailureSimulated();
    return _inner.updateShots(shotIds, change);
  }

  @override
  Future<ShotLibraryIndex> setFavorite(
    String shotId, {
    required bool isFavorite,
  }) {
    _throwIfSaveFailureSimulated();
    return _inner.setFavorite(shotId, isFavorite: isFavorite);
  }

  @override
  Future<ShotLibraryIndex> convertStoredVideoToSdrIfHdr(String shotId) =>
      _inner.convertStoredVideoToSdrIfHdr(shotId);

  @override
  Future<ShotLibraryIndex> deleteShots(Set<String> shotIds) {
    _throwIfSaveFailureSimulated();
    return _inner.deleteShots(shotIds);
  }

  @override
  Future<ShotLibraryIndex> restoreShots(Set<String> shotIds) {
    _throwIfSaveFailureSimulated();
    return _inner.restoreShots(shotIds);
  }

  @override
  Future<ShotLibraryIndex> purgeShots(Set<String> shotIds) {
    _throwIfSaveFailureSimulated();
    return _inner.purgeShots(shotIds);
  }

  @override
  Future<ShotLibraryIndex> saveDefaultStyle(TrajectoryStyle style) {
    _throwIfSaveFailureSimulated();
    return _inner.saveDefaultStyle(style);
  }

  // 분석 판단값은 진단 기록이라 흉내와 무관하게 그대로 위임
  @override
  Future<void> saveAnalysisJudgement(
    String shotId,
    Map<String, Object?> judgementJson,
  ) => _inner.saveAnalysisJudgement(shotId, judgementJson);

  @override
  Future<Map<String, Object?>?> loadAnalysisJudgement(String shotId) =>
      _inner.loadAnalysisJudgement(shotId);

  void _throwIfSaveFailureSimulated() {
    if (_readSimulation().isSaveFailureSimulated) {
      throw StateError('simulated save failure (dev tools)');
    }
  }
}
