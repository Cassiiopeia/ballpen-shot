import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 직전 실행이 분석 도중 꺼졌음을 알리는 쪽 (main 이 분석 메모리 조절기에 연결, 시험에서는 null)
final interruptedPreviousRunCallbackProvider = Provider<void Function()?>(
  (Ref ref) => null,
);
