import 'package:flutter/foundation.dart';

import 'package:ballpen_shot/core/failure/failure_reason.dart';

/// 보관함 변경 실패 기록: 어떤 변경(favorite, delete 등)이 어떤 사유로 실패했는지
@immutable
class ShotLibraryFailure {
  const ShotLibraryFailure({required this.changeName, required this.reason});

  final String changeName;
  final FailureReason reason;
}
