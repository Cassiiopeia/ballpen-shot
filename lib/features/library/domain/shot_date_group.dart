import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/features/library/domain/shot.dart';

/// 보관함 거르기: all 전체, favorites 즐겨찾기만
enum ShotFilter { all, favorites }

/// 날짜 묶음: 만든 날(시각 없는 현지 날짜)과 그날 샷 목록
@immutable
class ShotDateGroup {
  const ShotDateGroup({required this.date, required this.shots});

  final DateTime date;
  final List<Shot> shots;
}
