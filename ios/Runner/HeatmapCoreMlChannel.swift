import Flutter
import Foundation
import onnxruntime_objc

/// 고정 크기 CoreML 히트맵 추론 채널 (#320): createSession > predict > closeSession
/// flutter_onnxruntime 플러그인은 CoreML 옵션(MLProgram·실행 장치)을 넘길 수 없어 세션을 직접 만듦 (가변 크기·기본 옵션은 빨라지지 않음)
/// 채널 이름·메서드·키는 lib/core/config/native_channel_names.dart, lib/features/auto_track/data/core_ml_heatmap_session.dart 와 같아야 함
final class HeatmapCoreMlChannel {
  private static let channelName = "kr.suhsaechan.ballpen_shot/heatmap_core_ml"
  private static let createSessionMethod = "createSession"
  private static let predictMethod = "predict"
  private static let closeSessionMethod = "closeSession"
  // 모델 입출력 이름·채널 수 (onnx_ball_model_runtime.dart 와 같음)
  private static let framesInputName = "frames"
  private static let heatmapOutputName = "heatmap"
  private static let frameChannelCount = 9
  // CoreML 옵션: MLProgram(기본 NeuralNetwork 는 고정 크기 컴파일 실패), CPU+GPU (fp32 그래프라 신경망 엔진은 쓰이지 않음)
  private static let coreMlOptions: [String: String] = [
    "ModelFormat": "MLProgram",
    "MLComputeUnits": "CPUAndGPU",
  ]
  // 세션 설정: 바쁜 대기 끔 (CoreML 이 못 맡은 연산은 CPU, onnx_ball_model_runtime.dart 와 같은 값)
  private static let sessionConfigs: [String: String] = [
    "mlas.disable_kleidiai": "1",
    "session.intra_op.allow_spinning": "0",
    "session.inter_op.allow_spinning": "0",
  ]
  private static let errorCode = "HEATMAP_CORE_ML_FAILED"

  private let channel: FlutterMethodChannel
  // 세션 생성·추론·닫기를 한 줄로 (메인 스레드 밖, 순서 보장)
  private let workQueue = DispatchQueue(label: "kr.suhsaechan.ballpen_shot.heatmap_core_ml")
  private var environment: ORTEnv?
  private var session: ORTSession?
  // 세션 입력 한 변 (화소, 0 = 세션 없음)
  private var fixedSide = 0

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: HeatmapCoreMlChannel.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    workQueue.async { [weak self] in
      guard let self = self else { return }
      do {
        let reply: Any?
        switch call.method {
        case HeatmapCoreMlChannel.createSessionMethod:
          try self.createSession(arguments)
          reply = nil
        case HeatmapCoreMlChannel.predictMethod:
          reply = try self.predict(arguments)
        case HeatmapCoreMlChannel.closeSessionMethod:
          self.closeSession()
          reply = nil
        default:
          DispatchQueue.main.async { result(FlutterMethodNotImplemented) }
          return
        }
        DispatchQueue.main.async { result(reply) }
      } catch {
        let message = error.localizedDescription
        DispatchQueue.main.async {
          result(FlutterError(code: HeatmapCoreMlChannel.errorCode, message: message, details: nil))
        }
      }
    }
  }

  /// 앱 번들 고정 크기 모델 > CoreML 세션 (이미 있으면 그대로)
  private func createSession(_ arguments: [String: Any]) throws {
    if session != nil { return }
    guard let assetKey = arguments["asset"] as? String,
      let side = arguments["side"] as? Int, side > 0
    else {
      throw HeatmapCoreMlError.invalidArguments
    }
    let lookupKey = FlutterDartProject.lookupKey(forAsset: assetKey)
    guard let modelPath = Bundle.main.path(forResource: lookupKey, ofType: nil) else {
      throw HeatmapCoreMlError.modelNotFound(assetKey)
    }
    let options = try ORTSessionOptions()
    for (key, value) in HeatmapCoreMlChannel.sessionConfigs {
      try options.addConfigEntry(withKey: key, value: value)
    }
    try options.appendCoreMLExecutionProvider(withOptionsV2: HeatmapCoreMlChannel.coreMlOptions)
    let env = try environment ?? ORTEnv(loggingLevel: .warning)
    environment = env
    session = try ORTSession(env: env, modelPath: modelPath, sessionOptions: options)
    fixedSide = side
  }

  /// 입력 [1, 9, 높이, 너비] > 오른쪽·아래 0 채움 [1, 9, 한 변, 한 변] > 추론 > 출력에서 높이 x 너비만
  private func predict(_ arguments: [String: Any]) throws -> FlutterStandardTypedData {
    guard let session = session else { throw HeatmapCoreMlError.noSession }
    guard let frames = arguments["frames"] as? FlutterStandardTypedData,
      let height = arguments["height"] as? Int,
      let width = arguments["width"] as? Int,
      height > 0, width > 0, height <= fixedSide, width <= fixedSide,
      frames.data.count == HeatmapCoreMlChannel.frameChannelCount * height * width * MemoryLayout<Float>.size
    else {
      throw HeatmapCoreMlError.invalidArguments
    }
    let side = fixedSide
    let padded = HeatmapCoreMlChannel.padFrames(frames.data, height: height, width: width, side: side)
    let input = try ORTValue(
      tensorData: padded,
      elementType: .float,
      shape: [1, NSNumber(value: HeatmapCoreMlChannel.frameChannelCount), NSNumber(value: side), NSNumber(value: side)]
    )
    let outputs = try session.run(
      withInputs: [HeatmapCoreMlChannel.framesInputName: input],
      outputNames: Set([HeatmapCoreMlChannel.heatmapOutputName]),
      runOptions: nil
    )
    guard let output = outputs[HeatmapCoreMlChannel.heatmapOutputName] else {
      throw HeatmapCoreMlError.missingOutput
    }
    let heatmap = try output.tensorData() as Data
    guard heatmap.count >= side * side * MemoryLayout<Float>.size else {
      throw HeatmapCoreMlError.missingOutput
    }
    return FlutterStandardTypedData(
      float32: HeatmapCoreMlChannel.cropHeatmap(heatmap, height: height, width: width, side: side)
    )
  }

  private func closeSession() {
    session = nil
    fixedSide = 0
  }

  /// 채널마다 줄 단위 복사 (나머지는 0)
  private static func padFrames(_ frames: Data, height: Int, width: Int, side: Int) -> NSMutableData {
    let floatSize = MemoryLayout<Float>.size
    let padded = NSMutableData(length: frameChannelCount * side * side * floatSize)!
    frames.withUnsafeBytes { (source: UnsafeRawBufferPointer) in
      let target = padded.mutableBytes
      for channelIndex in 0..<frameChannelCount {
        for row in 0..<height {
          let sourceOffset = ((channelIndex * height + row) * width) * floatSize
          let targetOffset = ((channelIndex * side + row) * side) * floatSize
          memcpy(target + targetOffset, source.baseAddress! + sourceOffset, width * floatSize)
        }
      }
    }
    return padded
  }

  /// [1, 1, 한 변, 한 변] > 위·왼쪽 높이 x 너비
  private static func cropHeatmap(_ heatmap: Data, height: Int, width: Int, side: Int) -> Data {
    let floatSize = MemoryLayout<Float>.size
    var cropped = Data(count: height * width * floatSize)
    cropped.withUnsafeMutableBytes { (target: UnsafeMutableRawBufferPointer) in
      heatmap.withUnsafeBytes { (source: UnsafeRawBufferPointer) in
        for row in 0..<height {
          memcpy(target.baseAddress! + row * width * floatSize, source.baseAddress! + row * side * floatSize, width * floatSize)
        }
      }
    }
    return cropped
  }
}

private enum HeatmapCoreMlError: LocalizedError {
  case invalidArguments
  case modelNotFound(String)
  case noSession
  case missingOutput

  var errorDescription: String? {
    switch self {
    case .invalidArguments: return "invalid arguments"
    case .modelNotFound(let asset): return "model not found: \(asset)"
    case .noSession: return "no session"
    case .missingOutput: return "missing heatmap output"
    }
  }
}
