/// 추론 실행 장치 (#320): 정식 빌드는 cpu, 테스트 빌드는 플랫폼 권장 장치가 기본 (개발자 도구에서 바꿈)
/// 히트맵 모델에만 적용, 실패·비정상 출력·가속 분석 중 앱 종료면 CPU 로 돌아감 (소리 모델은 작아 항상 CPU)
enum InferenceAccelerator {
  cpu('CPU'),
  xnnpack('XNNPACK'),
  nnapi('NNAPI'),
  coreMl('CoreML');

  const InferenceAccelerator(this.label);

  // 현장 기록·개발자 도구 표시 이름
  final String label;

  /// 앱이 뒤에 있어도 돌릴 수 있는지: CoreML 은 GPU 를 써 iOS 가 백그라운드에서 막음
  bool get canRunInBackground => this != coreMl;

  /// 이 플랫폼에서 고를 수 있는 장치: Android CPU·XNNPACK·NNAPI, iOS CPU·XNNPACK·CoreML
  static List<InferenceAccelerator> availableFor({required bool isIos}) =>
      <InferenceAccelerator>[cpu, xnnpack, if (isIos) coreMl else nnapi];

  /// 테스트 빌드 기본 장치: iOS CoreML(고정 크기 MLProgram), Android XNNPACK
  /// Android NNAPI 는 고르지 않음: 히트맵 모델이 가변 크기라 ORT NNAPI 가 연산을 CPU 로 돌리고, Android 15 부터 지원 중단
  static InferenceAccelerator recommendedFor({required bool isIos}) =>
      isIos ? coreMl : xnnpack;
}
