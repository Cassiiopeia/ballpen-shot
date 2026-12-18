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

  static const String _rejectedMessage = '영상만 가져올 수 있어요';
  static const String _failedMessage = '영상을 가져오지 못했어요. 다시 공유해 주세요';
  static const String _partlyMissedMessage = '일부 영상은 가져오지 못했어요. 다시 공유해 주세요';

  // 앱 캐시에 복사한 영상 경로 (받은 순서)
  final List<String> videoPaths;
  // 영상이 아니라 거절한 수
  final int rejectedCount;
  // 읽기·복사에 실패한 수
  final int failedCount;

  /// 가져오지 못한 것이 있으면 안내 한 줄, 모두 가져왔으면 null
  String? get problemMessage {
    if (rejectedCount + failedCount == 0) return null;
    if (videoPaths.isNotEmpty) return _partlyMissedMessage;
    return failedCount > 0 ? _failedMessage : _rejectedMessage;
  }
}
