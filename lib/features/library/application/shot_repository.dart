import 'package:ballpen_shot/core/video/analysis_range.dart';
import 'package:ballpen_shot/features/library/domain/shot.dart';
import 'package:ballpen_shot/features/library/domain/shot_analysis.dart';
import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 최신 샷 > 바꾼 샷 (now는 저장소 시계)
typedef ShotChange = Shot Function(Shot latestShot, DateTime now);

/// 샷 저장소 계약: 색인 읽기, 샷 만들기·갱신·묶음 갱신·즐겨찾기·삭제·되살리기·완전 삭제, 기본 스타일 저장, 샷별 분석 판단값 저장·읽기
/// 바꾸는 작업은 모두 바뀐 뒤의 색인을 돌려줌
abstract class ShotRepository {
  /// 상대 경로의 기준 폴더 (loadIndex 이후 유효, 파일이 없는 저장소는 null)
  String? get storageRootPath;

  Future<ShotLibraryIndex> loadIndex();

  /// 새 샷: 영상 복사 > 미리보기 추출 > 색인 끝에 기록
  Future<ShotLibraryIndex> createShot({
    required String sourceVideoPath,
    required double videoAspectRatio,
    required ShotContent content,
    ShotAnalysis? analysis,
    bool isDailyAnalysisUncounted = false,
    AnalysisRange? clearedAnalysisRange,
  });

  /// 샷 하나 갱신: 최신 샷 읽기 > change 적용 > 기록 (편집 저장·분석 기록 공용 단일 경로, 없는 id면 StateError)
  Future<ShotLibraryIndex> updateShot(String shotId, ShotChange change);

  /// 여러 샷을 색인 쓰기 1번으로 갱신 (없는 id는 건너뜀, 미리보기 장면이 바뀌지 않는 변경용)
  Future<ShotLibraryIndex> updateShots(Set<String> shotIds, ShotChange change);

  Future<ShotLibraryIndex> setFavorite(
    String shotId, {
    required bool isFavorite,
  });

  /// 예전에 가져온 HDR 영상 샷을 SDR 사본으로 교체 (원본은 .hdr_original 로 보존, 미리보기 다시 만듦, 이미 SDR 이거나 실패면 그대로)
  Future<ShotLibraryIndex> convertStoredVideoToSdrIfHdr(String shotId);

  /// 최근 삭제로 옮김 (파일은 그대로, 30일 뒤 자동 정리)
  Future<ShotLibraryIndex> deleteShots(Set<String> shotIds);

  /// 최근 삭제 > 보관함으로 되살림
  Future<ShotLibraryIndex> restoreShots(Set<String> shotIds);

  /// 최근 삭제에서 완전히 지움: 색인에서 제거 > 영상 사본·미리보기·분석 판단값 파일 삭제 (되돌릴 수 없음)
  Future<ShotLibraryIndex> purgeShots(Set<String> shotIds);

  Future<ShotLibraryIndex> saveDefaultStyle(TrajectoryStyle style);

  /// 샷의 최근 분석 판단값 JSON 교체 (색인과 별개 파일, 형식은 auto_track AnalysisJudgement)
  Future<void> saveAnalysisJudgement(
    String shotId,
    Map<String, Object?> judgementJson,
  );

  /// 샷의 분석 판단값 JSON (저장한 적 없거나 읽을 수 없으면 null)
  Future<Map<String, Object?>?> loadAnalysisJudgement(String shotId);
}
