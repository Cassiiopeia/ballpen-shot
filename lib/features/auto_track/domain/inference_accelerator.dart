/// 추론 실행 장치 (#320): cpu 가 기본, 나머지는 테스트 빌드 개발자 도구에서만 고름 (실기기 확인 전 정식 빌드 기본값 아님)
/// 히트맵 모델에만 적용, 실패하면 CPU 로 돌아감 (소리 모델은 작아 항상 CPU)
enum InferenceAccelerator {
  cpu('CPU'),
  xnnpack('XNNPACK'),
  nnapi('NNAPI'),
  coreMl('CoreML');

  const InferenceAccelerator(this.label);

  // 현장 기록·개발자 도구 표시 이름
  final String label;

  /// 이 플랫폼에서 고를 수 있는 장치: Android CPU·XNNPACK·NNAPI, iOS CPU·XNNPACK·CoreML
  static List<InferenceAccelerator> availableFor({required bool isIos}) =>
      <InferenceAccelerator>[cpu, xnnpack, if (isIos) coreMl else nnapi];
}
