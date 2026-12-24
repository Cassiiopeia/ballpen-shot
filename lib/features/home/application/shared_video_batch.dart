/// 가져오지 못한 사유 3개: 영상 아님, 읽기·복사 실패, 일부만 실패
enum SharedVideoProblem { rejected, failed, partlyMissed }

/// 다른 앱에서 한 번에 공유받은 영상 묶음 (#332)
class SharedVideoBatch {
  const SharedVideoBatch({
    this.videoPaths = const <String>[],
    this.rejectedCount = 0,
    this.failedCount = 0,
  });

  /// 네이티브 응답 > 묶음 (없거나 모양이 다른 값은 0·빈 목록)
  factory SharedVideoBatch.fromMap(Map<Object?, Object?> map) {
    final Object? videoPaths = map['videoPaths'];
    final Object? rejectedCount = map['rejectedCount'];
    final Object? failedCount = map['failedCount'];
    return SharedVideoBatch(
      videoPaths: videoPaths is List
          ? videoPaths.whereType<String>().toList()
          : const <String>[],
      rejectedCount: rejectedCount is int ? rejectedCount : 0,
      failedCount: failedCount is int ? failedCount : 0,
    );
  }

  // 앱 캐시에 복사한 영상 경로 (받은 순서)
  final List<String> videoPaths;
  // 영상이 아니라 거절한 수
  final int rejectedCount;
  // 읽기·복사에 실패한 수
  final int failedCount;

  /// 가져오지 못한 것이 있으면 사유, 모두 가져왔으면 null
  SharedVideoProblem? get problem {
    if (rejectedCount + failedCount == 0) return null;
    if (videoPaths.isNotEmpty) return SharedVideoProblem.partlyMissed;
    return failedCount > 0
        ? SharedVideoProblem.failed
        : SharedVideoProblem.rejected;
  }
}
