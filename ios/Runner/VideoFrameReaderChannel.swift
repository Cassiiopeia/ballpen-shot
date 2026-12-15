import Flutter
import Foundation

/// 영상 프레임 순차 읽기 채널 (#197): readFrames(영상 경로, 시각 목록, 목표 크기, 화소 형식, 영역), releaseVideo(영상 경로)
/// 영상마다 전용 직렬 큐 1개에 상주 세션, 세션 최대 2개(요청 maximumSessionCount 로 1~2, #223 메모리 예산 등급), 30초 쉬면 닫음
/// 채널 이름·메서드·인자는 lib/core/config/native_channel_names.dart, native_sequential_frame_reader.dart, android VideoFrameReaderChannel.kt 와 같아야 함
final class VideoFrameReaderChannel {
  private static let channelName = "kr.suhsaechan.ballpen_shot/video_frame_reader"
  private static let readFramesMethod = "readFrames"
  private static let releaseVideoMethod = "releaseVideo"
  // 실패 코드: 앱은 이 코드면 썸네일 경로로 대체
  private static let readFailedCode = "read_failed"
  // 세션 상한 기본·허용 범위 (요청 인자가 없거나 범위 밖이면 기본)
  private static let defaultMaximumSessionCount = 2
  private static let allowedSessionCountRange = 1...2
  private static let idleReleaseSeconds = 30.0

  /// 세션 1개 자리: 전용 직렬 큐, 첫 요청 때 만드는 세션, 쉼 닫기 예약
  private final class SessionSlot {
    let queue = DispatchQueue(label: "VideoFrameReader", qos: .userInitiated)
    // 세션 큐에서만 접근
    var session: SequentialFrameSession?
    var idleRelease: DispatchWorkItem?
  }

  private let channel: FlutterMethodChannel
  // 영상 경로 > 세션 자리, 최근 사용 순 경로 (메인 스레드에서만 접근)
  private var slotByPath: [String: SessionSlot] = [:]
  private var recentPaths: [String] = []

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: VideoFrameReaderChannel.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case VideoFrameReaderChannel.readFramesMethod: self.readFrames(call, result: result)
      case VideoFrameReaderChannel.releaseVideoMethod:
        if let arguments = call.arguments as? [String: Any], let videoPath = arguments["videoPath"] as? String {
          self.closeSlot(videoPath)
        }
        result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  /// 요청 해석 > 세션 큐에서 읽기 > 메인 스레드로 결과 (실패는 read_failed)
  private func readFrames(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let arguments = call.arguments as? [String: Any],
      let videoPath = arguments["videoPath"] as? String,
      let request = VideoFrameReaderChannel.parseRequest(arguments)
    else {
      result(FlutterError(code: VideoFrameReaderChannel.readFailedCode, message: "bad request", details: nil))
      return
    }
    let slot = slotFor(videoPath, maximumSessionCount: VideoFrameReaderChannel.parseSessionCount(arguments))
    slot.idleRelease?.cancel()
    slot.queue.async { [weak self] in
      var reply: Any
      do {
        let session = try slot.session ?? SequentialFrameSession(videoPath: videoPath)
        slot.session = session
        let frameResult = try session.readFrames(request)
        reply = [
          "width": frameResult.displayWidth,
          "height": frameResult.displayHeight,
          "isCropped": frameResult.isCropped,
          "frames": frameResult.frames.map { FlutterStandardTypedData(bytes: $0) },
        ] as [String: Any]
      } catch {
        // 실패한 세션은 버림 (다음 요청은 새로 열거나 앱이 대체 경로로 감)
        slot.session?.release()
        slot.session = nil
        reply = FlutterError(
          code: VideoFrameReaderChannel.readFailedCode, message: "\(error)", details: nil)
      }
      DispatchQueue.main.async {
        self?.scheduleIdleRelease(slot, videoPath: videoPath)
        result(reply)
      }
    }
  }

  private static func parseRequest(_ arguments: [String: Any]) -> FrameReadRequest? {
    guard let timestamps = arguments["timestampsMicroseconds"] as? [NSNumber], !timestamps.isEmpty,
      let outputWidth = arguments["outputWidth"] as? Int,
      let outputHeight = arguments["outputHeight"] as? Int,
      let pixelFormat = arguments["pixelFormat"] as? String, pixelFormat == "gray" || pixelFormat == "rgb"
    else { return nil }
    var cropRegion: CGRect?
    if let crop = arguments["cropRegion"] as? [String: Int],
      let left = crop["left"], let top = crop["top"], let width = crop["width"], let height = crop["height"]
    {
      cropRegion = CGRect(x: left, y: top, width: width, height: height)
    }
    return FrameReadRequest(
      timestampsMicroseconds: timestamps.map { $0.int64Value }, outputWidth: outputWidth,
      outputHeight: outputHeight, isGray: pixelFormat == "gray", cropRegion: cropRegion,
      decodeLongSidePixels: arguments["decodeLongSidePixels"] as? Int)
  }

  /// 요청 세션 상한 (없거나 허용 범위 밖이면 기본 2)
  private static func parseSessionCount(_ arguments: [String: Any]) -> Int {
    guard let requested = arguments["maximumSessionCount"] as? Int,
      allowedSessionCountRange.contains(requested)
    else { return defaultMaximumSessionCount }
    return requested
  }

  /// 경로의 세션 자리 (없으면 만들고, 상한을 넘으면 이 경로 말고 오래 안 쓴 자리부터 닫음)
  private func slotFor(_ videoPath: String, maximumSessionCount: Int) -> SessionSlot {
    recentPaths.removeAll { $0 == videoPath }
    recentPaths.append(videoPath)
    // 등급이 내려가 상한이 줄면 다른 경로 세션부터 닫음 (지금 경로는 유지)
    let reservedCount = slotByPath[videoPath] == nil ? 1 : 0
    while slotByPath.count + reservedCount > maximumSessionCount,
      let oldest = recentPaths.first(where: { $0 != videoPath })
    {
      closeSlot(oldest)
    }
    if let existing = slotByPath[videoPath] { return existing }
    let slot = SessionSlot()
    slotByPath[videoPath] = slot
    if !recentPaths.contains(videoPath) { recentPaths.append(videoPath) }
    return slot
  }

  private func scheduleIdleRelease(_ slot: SessionSlot, videoPath: String) {
    guard slotByPath[videoPath] === slot else { return }
    slot.idleRelease?.cancel()
    let release = DispatchWorkItem { [weak self] in self?.closeSlot(videoPath) }
    slot.idleRelease = release
    DispatchQueue.main.asyncAfter(deadline: .now() + VideoFrameReaderChannel.idleReleaseSeconds, execute: release)
  }

  /// 자리 닫기: 목록에서 빼고, 세션 큐에서 해제 (진행 중 요청은 끝난 뒤)
  private func closeSlot(_ videoPath: String) {
    recentPaths.removeAll { $0 == videoPath }
    guard let slot = slotByPath.removeValue(forKey: videoPath) else { return }
    slot.idleRelease?.cancel()
    slot.queue.async {
      slot.session?.release()
      slot.session = nil
    }
  }
}
