# ONNX Runtime C/C++ 정적 라이브러리 (#148): 공식 배포처(download.onnxruntime.ai) 중단으로
# flutter_onnxruntime 이 SPM 에서 쓰는 masicai 재포장본(같은 ORT 1.28.0 바이너리, 라이브러리형 xcframework)을 CocoaPods 로 받음
Pod::Spec.new do |s|
  s.name             = 'onnxruntime-c'
  s.version          = '1.28.0'
  s.summary          = 'ONNX Runtime C/C++ library (masicai repackaged library xcframework)'
  s.homepage         = 'https://github.com/masicai/onnxruntime-swift-package-manager'
  s.license          = { :type => 'MIT' }
  s.authors          = { 'ONNX Runtime' => 'onnxruntime@microsoft.com' }
  s.source           = {
    :http => 'https://github.com/masicai/onnxruntime-swift-package-manager/releases/download/1.28.0/onnxruntime-libs-1.28.0.zip',
    :sha256 => '7e031979787f2da0f3ff45d18431db93c4443033020b210413b287a855870c3c'
  }
  s.platform         = :ios, '16.0'
  s.vendored_frameworks = 'onnxruntime.xcframework'
  s.static_framework = true
  s.weak_frameworks  = 'CoreML'
  s.libraries        = 'c++'
end
