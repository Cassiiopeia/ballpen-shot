import AVFoundation
import CoreGraphics
import Foundation

/// 프레임 읽기 요청: 시각(마이크로초, 요청 순서), 목표 크기(contain), 화소 형식(gray·rgb), 표시 화면 영역(없으면 전체)
/// decodeLongSidePixels: 디코더 출력 긴 변 상한 (없으면 원본 크기로 디코드)
struct FrameReadRequest {
  let timestampsMicroseconds: [Int64]
  let outputWidth: Int
  let outputHeight: Int
  let isGray: Bool
  let cropRegion: CGRect?
  let decodeLongSidePixels: Int?
}

/// 읽은 프레임: 표시 화면 크기, 영역을 잘랐는지, 요청 순서 화소
struct FrameReadResult {
  let displayWidth: Int
  let displayHeight: Int
  let isCropped: Bool
  let frames: [Data]
}

enum SequentialFrameError: Error {
  case noVideoTrack
  case readerFailed(String)
  case noFrame
}

/// 영상 1개 상주 순차 읽기 (#197): AVAssetReader 로 앞으로만 디코드, 요청 시각에 보이는 프레임(표시 시각 <= 요청)만 그림
/// 다음 요청이 지금 위치 뒤 가까이면 이어서, 지난 프레임이거나 2초 넘게 앞이면 그 시각부터 읽기를 다시 만듦
/// 회전·축소(고품질 보간)는 pro_video_editor 썸네일 경로(AVAssetImageGenerator + CGContext)와 같은 방식, JPEG 만 없음
/// 한 세션 큐에서만 호출
final class SequentialFrameSession {
  // 다음 목표가 이보다 멀면 이어 읽지 않고 그 시각부터 다시 읽음 (Android 와 같은 값)
  private static let minimumSkipAheadSeconds = 2.0
  // 밝기 환산 가중치 (합 256, lib encoded_frame_decoder.dart 와 같은 값): 빨강, 초록, 파랑
  private static let redLumaWeight = 77
  private static let greenLumaWeight = 150
  private static let blueLumaWeight = 29

  private let asset: AVURLAsset
  private let track: AVAssetTrack
  // 표시 방향 크기 (회전 반영)
  private let displaySize: CGSize
  private let preferredTransform: CGAffineTransform
  private var reader: AVAssetReader?
  private var trackOutput: AVAssetReaderTrackOutput?
  // 지금 위치 표본, 미리 꺼낸 다음 표본 (다음 표본을 봐야 지금 표본이 요청 시각에 보이는 프레임인지 앎)
  private var currentSample: CMSampleBuffer?
  private var lookaheadSample: CMSampleBuffer?
  // 지금 읽기의 디코드 긴 변 상한 (없으면 원본 크기)
  private var activeDecodeLongSidePixels: Int?

  init(videoPath: String) throws {
    asset = AVURLAsset(url: URL(fileURLWithPath: videoPath))
    guard let videoTrack = asset.tracks(withMediaType: .video).first else {
      throw SequentialFrameError.noVideoTrack
    }
    track = videoTrack
    preferredTransform = videoTrack.preferredTransform
    let rotatedRect = CGRect(origin: .zero, size: videoTrack.naturalSize).applying(preferredTransform)
    displaySize = CGSize(width: abs(rotatedRect.width), height: abs(rotatedRect.height))
  }

  /// 요청 시각 > 그 시각에 보이는 프레임 > 목표 크기로 그려 포장 (못 읽으면 실패)
  func readFrames(_ request: FrameReadRequest) throws -> FrameReadResult {
    // 디코드 크기가 달라지면 읽기를 새로 만듦 (출력 크기는 읽기 시작 때만 정해짐)
    if request.decodeLongSidePixels != activeDecodeLongSidePixels {
      release()
      activeDecodeLongSidePixels = request.decodeLongSidePixels
    }
    let renderSize = renderSizeOf(request.outputWidth, request.outputHeight)
    let crop = request.cropRegion.flatMap { region in
      CGRect(x: 0, y: 0, width: renderSize.width, height: renderSize.height).contains(region) && !region.isEmpty
        ? region : nil
    }
    let packRegion = crop ?? CGRect(x: 0, y: 0, width: renderSize.width, height: renderSize.height)
    let order = request.timestampsMicroseconds.indices.sorted {
      request.timestampsMicroseconds[$0] < request.timestampsMicroseconds[$1]
    }
    var frames = [Data?](repeating: nil, count: request.timestampsMicroseconds.count)
    var packedByPresentation: (time: CMTime, data: Data)?
    for position in order {
      let target = CMTime(value: request.timestampsMicroseconds[position], timescale: 1_000_000)
      let sample = try sampleShown(at: target)
      let presentation = CMSampleBufferGetPresentationTimeStamp(sample)
      if let packed = packedByPresentation, packed.time == presentation {
        frames[position] = packed.data
        continue
      }
      let data = try render(sample, renderSize: renderSize, region: packRegion, isGray: request.isGray)
      packedByPresentation = (presentation, data)
      frames[position] = data
    }
    return FrameReadResult(
      displayWidth: renderSize.width, displayHeight: renderSize.height,
      isCropped: crop != nil, frames: frames.map { $0! })
  }

  func release() {
    reader?.cancelReading()
    reader = nil
    trackOutput = nil
    currentSample = nil
    lookaheadSample = nil
  }

  /// 목표 시각에 보이는 표본 (표시 시각 <= 목표인 마지막, 목표가 첫 표본보다 앞이면 첫 표본)
  private func sampleShown(at target: CMTime) throws -> CMSampleBuffer {
    if shouldRestart(before: target) { try restartReading(at: target) }
    if currentSample == nil { currentSample = try readNextSample() }
    guard var shown = currentSample else { throw SequentialFrameError.noFrame }
    while true {
      if lookaheadSample == nil { lookaheadSample = try readNextSample() }
      // 끝이거나 다음 표본이 목표 뒤 > 지금 표본이 목표 시각에 보이는 프레임
      guard let next = lookaheadSample, CMSampleBufferGetPresentationTimeStamp(next) <= target else {
        return shown
      }
      shown = next
      currentSample = next
      lookaheadSample = nil
    }
  }

  private func readNextSample() throws -> CMSampleBuffer? {
    guard let reader = reader, let output = trackOutput else { return nil }
    while let sample = output.copyNextSampleBuffer() {
      if CMSampleBufferGetImageBuffer(sample) != nil { return sample }
    }
    if reader.status == .failed {
      throw SequentialFrameError.readerFailed(reader.error?.localizedDescription ?? "unknown")
    }
    return nil
  }

  /// 다시 읽기 판정: 처음, 목표가 지금 표본보다 앞, 목표가 2초 넘게 앞
  private func shouldRestart(before target: CMTime) -> Bool {
    guard reader != nil, let current = currentSample else { return true }
    let currentTime = CMSampleBufferGetPresentationTimeStamp(current)
    if target < currentTime { return true }
    return CMTimeGetSeconds(target - currentTime) > SequentialFrameSession.minimumSkipAheadSeconds
  }

  /// 목표 시각 조금 앞부터 끝까지 읽기 다시 만들기 (앞 키프레임부터 디코드는 AVAssetReader 가 함)
  private func restartReading(at target: CMTime) throws {
    release()
    let newReader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: decoderOutputSettings())
    output.alwaysCopiesSampleData = false
    let frameDuration = track.minFrameDuration.isValid ? track.minFrameDuration : CMTime(value: 1, timescale: 30)
    let start = CMTimeMaximum(.zero, target - frameDuration)
    newReader.timeRange = CMTimeRange(start: start, end: asset.duration)
    newReader.add(output)
    guard newReader.startReading() else {
      throw SequentialFrameError.readerFailed(newReader.error?.localizedDescription ?? "start failed")
    }
    reader = newReader
    trackOutput = output
  }

  /// 디코더 출력 설정: BGRA, 긴 변 상한이 있고 원본이 더 크면 그 크기로 디코드 (원본 방향 기준, 짝수)
  private func decoderOutputSettings() -> [String: Any] {
    var settings: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    let natural = track.naturalSize
    let naturalLongSide = max(natural.width, natural.height)
    guard let limit = activeDecodeLongSidePixels, CGFloat(limit) < naturalLongSide else { return settings }
    let scale = CGFloat(limit) / naturalLongSide
    settings[kCVPixelBufferWidthKey as String] = Int(natural.width * scale) / 2 * 2
    settings[kCVPixelBufferHeightKey as String] = Int(natural.height * scale) / 2 * 2
    return settings
  }

  /// 목표 크기 (contain, 썸네일 경로와 같은 계산·버림)
  private func renderSizeOf(_ outputWidth: Int, _ outputHeight: Int) -> (width: Int, height: Int) {
    let scale = min(CGFloat(outputWidth) / displaySize.width, CGFloat(outputHeight) / displaySize.height)
    return (max(1, Int(displaySize.width * scale)), max(1, Int(displaySize.height * scale)))
  }

  /// 표본 > 회전·축소해 RGBA 로 그리기 > 영역을 회색 또는 RGB 로 포장
  private func render(
    _ sample: CMSampleBuffer, renderSize: (width: Int, height: Int), region: CGRect, isGray: Bool
  ) throws -> Data {
    guard let pixelBuffer = CMSampleBufferGetImageBuffer(sample) else { throw SequentialFrameError.noFrame }
    let rgba = try FrameImageConverter.drawRotated(
      pixelBuffer, transform: preferredTransform, width: renderSize.width, height: renderSize.height,
      region: region)
    return SequentialFrameSession.pack(rgba, regionWidth: Int(region.width), isGray: isGray)
  }

  /// 영역 RGBA > 회색 또는 RGB 로 포장 (결과 Data 에 바로 써서 중간 배열·Data 복사 없음)
  private static func pack(_ rgba: [UInt8], regionWidth: Int, isGray: Bool) -> Data {
    let pixelCount = rgba.count / 4
    var output = Data(count: pixelCount * (isGray ? 1 : 3))
    rgba.withUnsafeBufferPointer { source in
      output.withUnsafeMutableBytes { (destination: UnsafeMutableRawBufferPointer) in
        var outputIndex = 0
        var index = 0
        for _ in 0..<pixelCount {
          let red = Int(source[index]), green = Int(source[index + 1]), blue = Int(source[index + 2])
          if isGray {
            destination[outputIndex] = UInt8((redLumaWeight * red + greenLumaWeight * green + blueLumaWeight * blue) >> 8)
            outputIndex += 1
          } else {
            destination[outputIndex] = UInt8(red)
            destination[outputIndex + 1] = UInt8(green)
            destination[outputIndex + 2] = UInt8(blue)
            outputIndex += 3
          }
          index += 4
        }
      }
    }
    return output
  }
}
