import Flutter
import UIKit
import os

/// 기기 메모리 예산 채널 (#223): readMemoryBudget(앱 > 네이티브), onMemoryWarning(네이티브 > 앱, 메모리 경고 즉시)
/// 채널 이름·메서드·키는 lib/core/config/native_channel_names.dart, platform_memory_budget_reader.dart, android MemoryBudgetChannel.kt 와 같아야 함
final class MemoryBudgetChannel {
  private static let channelName = "kr.suhsaechan.ballpen_shot/memory_budget"
  private static let readMemoryBudgetMethod = "readMemoryBudget"
  private static let memoryWarningMethod = "onMemoryWarning"
  // 경고 출처 이름 (앱 기록용)
  private static let memoryWarningSource = "iosMemoryWarning"
  private static let bytesPerMegabyte: UInt64 = 1024 * 1024

  private let channel: FlutterMethodChannel
  private var memoryWarningObserver: NSObjectProtocol?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: MemoryBudgetChannel.channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == MemoryBudgetChannel.readMemoryBudgetMethod else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(MemoryBudgetChannel.readMemoryBudget())
    }
    // 메모리 경고는 메인 스레드로 옴 > 앱에 바로 전달 (분석 등급 한 단계 낮춤)
    memoryWarningObserver = NotificationCenter.default.addObserver(
      forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
    ) { [weak self] _ in
      self?.channel.invokeMethod(MemoryBudgetChannel.memoryWarningMethod, arguments: MemoryBudgetChannel.memoryWarningSource)
    }
  }

  deinit {
    if let observer = memoryWarningObserver {
      NotificationCenter.default.removeObserver(observer)
    }
  }

  // availableMb: 앱 한도까지 남은 양 (os_proc_available_memory, 시뮬레이터 등 한도 모르면 0), physicalMb: 물리 RAM
  private static func readMemoryBudget() -> [String: Any] {
    return [
      "platform": "ios",
      "availableMb": Int(UInt64(os_proc_available_memory()) / bytesPerMegabyte),
      "physicalMb": Int(ProcessInfo.processInfo.physicalMemory / bytesPerMegabyte),
    ]
  }
}
