package kr.suhsaechan.ballpen_shot

import android.app.ActivityManager
import android.content.Context
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.os.StatFs
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * 기기 상태 읽기 채널 (#184 현장 디버깅, 영상 가져오기 전 남은 저장 공간 확인 #472): 모델, 남은 메모리, 남은 저장 공간, 배터리, 발열
 * 채널 이름·메서드는 lib/core/config/native_channel_names.dart, platform_field_feedback_meta_reader.dart 와 같아야 함
 */
object DeviceStatusChannel {
    private const val CHANNEL_NAME = "kr.suhsaechan.ballpen_shot/device_status"
    private const val READ_DEVICE_STATUS_METHOD = "readDeviceStatus"
    private const val BYTES_PER_MEGABYTE = 1024L * 1024L

    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler { call, result ->
            if (call.method != READ_DEVICE_STATUS_METHOD) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            result.success(readDeviceStatus(context.applicationContext))
        }
    }

    // 읽지 못한 값은 빼고 돌려줌
    private fun readDeviceStatus(context: Context): Map<String, Any> {
        val status = mutableMapOf<String, Any>(
            "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "sdkInt" to Build.VERSION.SDK_INT,
        )
        val activityManager = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        if (activityManager != null) {
            val memoryInfo = ActivityManager.MemoryInfo()
            activityManager.getMemoryInfo(memoryInfo)
            status["freeMemoryMb"] = memoryInfo.availMem / BYTES_PER_MEGABYTE
            status["totalMemoryMb"] = memoryInfo.totalMem / BYTES_PER_MEGABYTE
            status["isLowMemory"] = memoryInfo.lowMemory
        }
        // 앱 저장 공간 남은 양 (영상 가져오기 전 확인용)
        runCatching { StatFs(context.filesDir.path).availableBytes / BYTES_PER_MEGABYTE }
            .onSuccess { status["freeDiskMb"] = it }
        val batteryManager = context.getSystemService(Context.BATTERY_SERVICE) as? BatteryManager
        val batteryPercent = batteryManager?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
        if (batteryPercent != null && batteryPercent >= 0) status["batteryPercent"] = batteryPercent
        // 발열 상태: 0 없음 ~ 6 종료 직전 (Android 10 이상)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val powerManager = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
            if (powerManager != null) status["thermalState"] = powerManager.currentThermalStatus
        }
        return status
    }
}
