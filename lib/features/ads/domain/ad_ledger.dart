/// 광고 노출 기록 (기기에 저장)
class AdLedger {
  const AdLedger({
    this.completedSaveCount = 0,
    this.adFreeSaveCredits = 0,
    this.returnAdCountToday = 0,
    this.returnAdDay = '',
    this.lastFullScreenAdAt,
  });

  factory AdLedger.fromJson(Map<String, Object?> json) => AdLedger(
    completedSaveCount: json['completedSaveCount'] as int? ?? 0,
    adFreeSaveCredits: json['adFreeSaveCredits'] as int? ?? 0,
    returnAdCountToday: json['returnAdCountToday'] as int? ?? 0,
    returnAdDay: json['returnAdDay'] as String? ?? '',
    lastFullScreenAdAt: DateTime.tryParse(
      json['lastFullScreenAdAt'] as String? ?? '',
    ),
  );

  // 끝까지 만든 영상 저장 횟수
  final int completedSaveCount;
  // 광고 없이 저장할 수 있는 남은 횟수 (보상형 광고로 적립)
  final int adFreeSaveCredits;
  // returnAdDay(yyyy-MM-dd) 하루 동안 띄운 복귀 전면 광고 수
  final int returnAdCountToday;
  final String returnAdDay;
  // 마지막 전면 광고 시각 (전 종류)
  final DateTime? lastFullScreenAdAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'completedSaveCount': completedSaveCount,
    'adFreeSaveCredits': adFreeSaveCredits,
    'returnAdCountToday': returnAdCountToday,
    'returnAdDay': returnAdDay,
    'lastFullScreenAdAt': lastFullScreenAdAt?.toIso8601String(),
  };

  AdLedger copyWith({
    int? completedSaveCount,
    int? adFreeSaveCredits,
    int? returnAdCountToday,
    String? returnAdDay,
    DateTime? lastFullScreenAdAt,
  }) => AdLedger(
    completedSaveCount: completedSaveCount ?? this.completedSaveCount,
    adFreeSaveCredits: adFreeSaveCredits ?? this.adFreeSaveCredits,
    returnAdCountToday: returnAdCountToday ?? this.returnAdCountToday,
    returnAdDay: returnAdDay ?? this.returnAdDay,
    lastFullScreenAdAt: lastFullScreenAdAt ?? this.lastFullScreenAdAt,
  );
}
