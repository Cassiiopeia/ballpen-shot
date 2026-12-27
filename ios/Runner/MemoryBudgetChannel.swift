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
  // footprintMb: 앱이 쓰는 메모리 (메모리 한도 판정 기준, 읽지 못하면 뺌), thermalState: 0 보통 ~ 3 위험
  private static func readMemoryBudget() -> [String: Any] {
    var budget: [String: Any] = [
      "platform": "ios",
      "availableMb": Int(UInt64(os_proc_available_memory()) / bytesPerMegabyte),
      "physicalMb": Int(ProcessInfo.processInfo.physicalMemory / bytesPerMegabyte),
      "thermalState": ProcessInfo.processInfo.thermalState.rawValue,
    ]
    budget["footprintMb"] = readFootprintMegabytes()
    // 느려진 분석의 원인 기록용, iOS 는 배터리 온도를 읽을 수 없음
    budget["cpuTimeMs"] = readCpuTimeMilliseconds()
    return budget
  }

  // 앱 프로세스가 지금까지 쓴 CPU 시간 (사용자 + 시스템)
  private static func readCpuTimeMilliseconds() -> Int? {
    var usage = rusage()
    guard getrusage(RUSAGE_SELF, &usage) == 0 else { return nil }
    let seconds = usage.ru_utime.tv_sec + usage.ru_stime.tv_sec
    let microseconds = Int(usage.ru_utime.tv_usec) + Int(usage.ru_stime.tv_usec)
    return seconds * 1000 + microseconds / 1000
  }

  private static func readFootprintMegabytes() -> Int? {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let result = withUnsafeMutablePointer(to: &info) { pointer in
      pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    guard result == KERN_SUCCESS else { return nil }
    return Int(info.phys_footprint / bytesPerMegabyte)
  }
}
