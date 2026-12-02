import 'package:ballpen_shot/features/library/domain/shot_content.dart';
import 'package:ballpen_shot/features/library/domain/shot_library_index.dart';
import 'package:ballpen_shot/features/trajectory/domain/trajectory_style.dart';

/// 샷 저장소 계약: 색인 읽기, 샷 만들기·갱신·즐겨찾기·삭제, 기본 스타일 저장
/// 바꾸는 작업은 모두 바뀐 뒤의 색인을 돌려줌
abstract class ShotRepository {
  /// 상대 경로의 기준 폴더 (loadIndex 이후 유효, 파일이 없는 저장소는 null)
  String? get storageRootPath;

  Future<ShotLibraryIndex> loadIndex();

  /// 새 샷: 영상 복사 > 미리보기 추출 > 색인 기록
  Future<ShotLibraryIndex> createShot({
    required String sourceVideoPath,
    required double videoAspectRatio,
    required ShotContent content,
  });

  /// 편집 내용만 갱신 (없는 id면 StateError)
  Future<ShotLibraryIndex> updateShotContent(
    String shotId,
    ShotContent content,
  );

  Future<ShotLibraryIndex> setFavorite(
    String shotId, {
    required bool isFavorite,
  });

  /// 색인에서 제거 > 영상 사본·미리보기 파일 삭제
  Future<ShotLibraryIndex> deleteShots(Set<String> shotIds);

  Future<ShotLibraryIndex> saveDefaultStyle(TrajectoryStyle style);
}
