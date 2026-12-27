package kr.suhsaechan.ballpen_shot

import android.app.ActivityManager
import android.content.ComponentCallbacks2
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.Configuration
import android.os.BatteryManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.Process
import android.system.Os
import android.system.OsConstants
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * 기기 메모리 예산 채널 (#223): readMemoryBudget(앱 > 네이티브), onMemoryWarning(네이티브 > 앱, onTrimMemory·onLowMemory 즉시)
 * 채널 이름·메서드·키는 lib/core/config/native_channel_names.dart, platform_memory_budget_reader.dart, ios MemoryBudgetChannel.swift 와 같아야 함
 */
class MemoryBudgetChannel(private val context: Context) {
    private var channel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    // 앱 전체 메모리 압박 받기 (화면이 없어도 앱 밖 분석 중 받음)
    private val memoryCallbacks = object : ComponentCallbacks2 {
        override fun onTrimMemory(level: Int) {
            if (isMemoryPressureLevel(level)) notifyMemoryWarning("androidTrimMemory:$level")
        }

        @Deprecated("ComponentCallbacks 기본 계약 (API 34 이후도 호출될 수 있어 유지)")
        override fun onLowMemory() = notifyMemoryWarning(LOW_MEMORY_SOURCE)

        override fun onConfigurationChanged(newConfig: Configuration) = Unit
    }

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL_NAME).also {
            it.setMethodCallHandler { call, result ->
                if (call.method != READ_MEMORY_BUDGET_METHOD) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                result.success(readMemoryBudget())
            }
        }
        context.applicationContext.registerComponentCallbacks(memoryCallbacks)
    }

    fun unregister() {
        context.applicationContext.unregisterComponentCallbacks(memoryCallbacks)
        channel?.setMethodCallHandler(null)
        channel = null
    }

    // 채널 호출은 메인 스레드에서
    private fun notifyMemoryWarning(source: String) {
        mainHandler.post { channel?.invokeMethod(MEMORY_WARNING_METHOD, source) }
    }

    // availableMb·thresholdMb·isLowMemory: 시스템 남은 메모리와 정리 시작 문턱, memoryClassMb·largeMemoryClassMb: Java 힙 한도, footprintMb: 앱 상주 메모리 (뒤 셋은 기록용)
    private fun readMemoryBudget(): Map<String, Any> {
        val budget = mutableMapOf<String, Any>("platform" to "android")
        val activityManager = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager ?: return budget
        val memoryInfo = ActivityManager.MemoryInfo()
        activityManager.getMemoryInfo(memoryInfo)
        budget["availableMb"] = memoryInfo.availMem / BYTES_PER_MEGABYTE
        budget["physicalMb"] = memoryInfo.totalMem / BYTES_PER_MEGABYTE
        budget["thresholdMb"] = memoryInfo.threshold / BYTES_PER_MEGABYTE
        budget["isLowMemory"] = memoryInfo.lowMemory
        budget["memoryClassMb"] = activityManager.memoryClass
        budget["largeMemoryClassMb"] = activityManager.largeMemoryClass
        readResidentMegabytes()?.let { budget["footprintMb"] = it }
        readThermalState()?.let { budget["thermalState"] = it }
        // 느려진 분석의 원인 기록용
        budget["cpuTimeMs"] = Process.getElapsedCpuTime()
        readBatteryTemperatureCelsius()?.let { budget["batteryTemperatureC"] = it }
        return budget
    }

    // 앱 상주 메모리(RSS): /proc/self/statm 둘째 값(페이지 수), 2초마다 불려 값이 싼 방법 사용
    private fun readResidentMegabytes(): Long? = runCatching {
        val residentPages = java.io.File("/proc/self/statm").readText().split(" ")[1].toLong()
        residentPages * Os.sysconf(OsConstants._SC_PAGESIZE) / BYTES_PER_MEGABYTE
    }.getOrNull()

    // 배터리 온도 (남아 있는 방송 값을 읽기만, 단위 0.1도)
    private fun readBatteryTemperatureCelsius(): Double? {
        val batteryStatus = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val tenthsOfDegree = batteryStatus?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) ?: 0
        return if (tenthsOfDegree > 0) tenthsOfDegree / 10.0 else null
    }

    // 발열 단계 0 보통 ~ 6 종료 직전 (Android 10 이상)
    private fun readThermalState(): Int? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        return (context.getSystemService(Context.POWER_SERVICE) as? PowerManager)?.currentThermalStatus
    }

    private companion object {
        const val CHANNEL_NAME = "kr.suhsaechan.ballpen_shot/memory_budget"
        const val READ_MEMORY_BUDGET_METHOD = "readMemoryBudget"
        const val MEMORY_WARNING_METHOD = "onMemoryWarning"
        const val LOW_MEMORY_SOURCE = "androidLowMemory"
        const val BYTES_PER_MEGABYTE = 1024L * 1024L
        // onTrimMemory 수준: 10 실행 중 부족, 15 실행 중 위험, 40 이상 백그라운드 정리 대상 (20 화면 숨김은 압박 아님)
        const val TRIM_MEMORY_RUNNING_LOW = 10
        const val TRIM_MEMORY_RUNNING_CRITICAL = 15
        const val TRIM_MEMORY_BACKGROUND = 40

        fun isMemoryPressureLevel(level: Int): Boolean =
            level == TRIM_MEMORY_RUNNING_LOW || level == TRIM_MEMORY_RUNNING_CRITICAL || level >= TRIM_MEMORY_BACKGROUND
    }
}
