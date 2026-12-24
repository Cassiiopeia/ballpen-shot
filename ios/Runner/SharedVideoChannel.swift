import Flutter
import UIKit

// 공유받은 영상 채널 (#332): App Group 보관함 > 앱 캐시로 옮겨 Dart 에 전달
// 채널 이름·메서드·키는 lib/features/home/data/method_channel_shared_video_inbox.dart,
// App Group·보관함 폴더는 ShareExtension/ShareViewController.swift 와 같아야 함
final class SharedVideoChannel {
  private static let channelName = "kr.suhsaechan.ballpen_shot/shared_video"
  private static let appGroupIdentifier = "group.kr.suhsaechan.ballpenShot"
  private static let inboxDirectoryName = "SharedVideoInbox"
  private static let cacheDirectoryName = "shared_videos"
  // 받은 사본 보관 시간 (하루)
  private static let copyLifetimeSeconds: TimeInterval = 24 * 60 * 60

  private let channel: FlutterMethodChannel
  private var activationObserver: NSObjectProtocol?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self, call.method == "takeState" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(self.takeState())
    }
    // 공유 확장에서 돌아온 경우
    activationObserver = NotificationCenter.default.addObserver(
      forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
    ) { [weak self] _ in
      self?.channel.invokeMethod("changed", arguments: nil)
    }
  }

  // 복사는 공유 확장에서 끝나 진행률 없음
  private func takeState() -> [String: Any] {
    let videoPaths = moveInboxToCache()
    let batches: [[String: Any]] = videoPaths.isEmpty ? [] : [["videoPaths": videoPaths]]
    return ["isCopying": false, "batches": batches]
  }

  // 오래된 사본 정리 > 보관함 항목을 받은 순서대로 캐시로 이동
  private func moveInboxToCache() -> [String] {
    let fileManager = FileManager.default
    guard
      let container = fileManager.containerURL(
        forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier),
      let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
    else { return [] }
    let cacheRoot = caches.appendingPathComponent(Self.cacheDirectoryName, isDirectory: true)
    deleteExpiredCopies(in: cacheRoot)
    // 공유 확장이 복사 중 꺼지면 남는 사본
    deleteExpiredCopies(in: container.appendingPathComponent("staging", isDirectory: true))
    let inbox = container.appendingPathComponent(Self.inboxDirectoryName, isDirectory: true)
    let entryNames = (try? fileManager.contentsOfDirectory(atPath: inbox.path)) ?? []
    var videoPaths: [String] = []
    for entryName in entryNames.sorted() {
      let target = cacheRoot.appendingPathComponent(entryName, isDirectory: true)
      do {
        try fileManager.createDirectory(at: cacheRoot, withIntermediateDirectories: true)
        try fileManager.moveItem(at: inbox.appendingPathComponent(entryName), to: target)
        let fileNames = try fileManager.contentsOfDirectory(atPath: target.path)
        videoPaths += fileNames.map { target.appendingPathComponent($0).path }
      } catch {
        NSLog("[shared video] move failed : %@", String(describing: type(of: error)))
      }
    }
    return videoPaths
  }

  private func deleteExpiredCopies(in cacheRoot: URL) {
    let fileManager = FileManager.default
    let expiredBefore = Date().addingTimeInterval(-Self.copyLifetimeSeconds)
    let entries =
      (try? fileManager.contentsOfDirectory(
        at: cacheRoot, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
    for entry in entries {
      let modifiedAt = try? entry.resourceValues(forKeys: [.contentModificationDateKey])
        .contentModificationDate
      if let modifiedAt, modifiedAt < expiredBefore {
        try? fileManager.removeItem(at: entry)
        NSLog("[shared video] expired copy deleted : %@", cacheRoot.lastPathComponent)
      }
    }
  }
}
