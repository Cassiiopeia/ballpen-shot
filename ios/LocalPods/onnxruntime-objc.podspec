# ONNX Runtime Objective-C 바인딩 (#148): 공식 pod 원본 zip 대신 masicai 저장소의 같은 objectivec 소스 (태그 1.28.1)
Pod::Spec.new do |s|
  s.name             = 'onnxruntime-objc'
  s.version          = '1.28.0'
  s.summary          = 'ONNX Runtime Objective-C API (sources from masicai fork)'
  s.homepage         = 'https://github.com/masicai/onnxruntime-swift-package-manager'
  s.license          = { :type => 'MIT' }
  s.authors          = { 'ONNX Runtime' => 'onnxruntime@microsoft.com' }
  s.source           = { :git => 'https://github.com/masicai/onnxruntime-swift-package-manager.git', :commit => 'ac7ec08b13ad959a4c5817df0cfae26e4d9811ab' }  # 태그 1.28.1 (태그 이동 대비 커밋 고정)
  s.platform         = :ios, '16.0'
  s.static_framework = true
  s.dependency 'onnxruntime-c', '1.28.0'
  s.requires_arc     = true
  s.compiler_flags   = ['-std=c++17', '-fobjc-arc-exceptions']
  s.public_header_files = [
    'objectivec/include/ort_enums.h', 'objectivec/include/ort_value.h', 'objectivec/include/ort_custom_op_registration.h',
    'objectivec/include/ort_env.h', 'objectivec/include/ort_session.h', 'objectivec/include/ort_coreml_execution_provider.h',
    'objectivec/include/ort_xnnpack_execution_provider.h', 'objectivec/include/onnxruntime.h'
  ]
  s.source_files = [
    'objectivec/include/*.h', 'objectivec/cxx_api.h', 'objectivec/cxx_utils.{h,mm}', 'objectivec/error_utils.{h,mm}',
    'objectivec/assert_arc_enabled.mm', 'objectivec/ort_enums.mm', 'objectivec/ort_enums_internal.h',
    'objectivec/ort_env.mm', 'objectivec/ort_env_internal.h', 'objectivec/ort_session.mm', 'objectivec/ort_session_internal.h',
    'objectivec/ort_value.mm', 'objectivec/ort_value_internal.h', 'objectivec/ort_coreml_execution_provider.mm',
    'objectivec/ort_xnnpack_execution_provider.mm'
  ]
  # ORT 헤더는 xcframework 안 Headers/onnxruntime/ (SPM 경로와 같은 접두사 사용)
  s.pod_target_xcconfig = {
    'HEADER_SEARCH_PATHS' => '"${PODS_TARGET_SRCROOT}/objectivec" "${PODS_XCFRAMEWORKS_BUILD_DIR}/onnxruntime-c/Headers"',
    'GCC_PREPROCESSOR_DEFINITIONS' => '$(inherited) SPM_BUILD=1',
    'OTHER_CPLUSPLUSFLAGS' => '-fvisibility=hidden -fvisibility-inlines-hidden'
  }
end
