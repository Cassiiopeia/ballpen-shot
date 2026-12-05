package kr.suhsaechan.ballpen_shot

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * 직전 프로세스 종료 사유 읽기 채널 (#198): Android 11(API 30) 이상 ApplicationExitInfo, 권한 불필요
 * 채널 이름·메서드는 lib/core/config/native_channel_names.dart, previous_process_exit_reader.dart 와 같아야 함
 */
object ProcessExitChannel {
    private const val CHANNEL_NAME = "kr.suhsaechan.ballpen_shot/process_exit"
    private const val READ_PREVIOUS_PROCESS_EXIT_METHOD = "readPreviousProcessExit"
    // 최근 기록에서 이 앱 메인 프로세스를 찾는 범위
    private const val MAXIMUM_RECORD_COUNT = 5

    fun register(context: Context, messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler { call, result ->
            if (call.method != READ_PREVIOUS_PROCESS_EXIT_METHOD) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            result.success(readPreviousProcessExit(context.applicationContext))
        }
    }

    // 읽지 못하면 unknown (Android 11 미만 포함)
    private fun readPreviousProcessExit(context: Context): Map<String, Any?> {
        val unknown = mapOf<String, Any?>("reason" to "unknown")
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return unknown
        return try {
            val activityManager =
                context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager ?: return unknown
            // 가장 최근 순, 이 앱 메인 프로세스(프로세스 이름 = 패키지 이름)만
            val record = activityManager
                .getHistoricalProcessExitReasons(context.packageName, 0, MAXIMUM_RECORD_COUNT)
                .firstOrNull { it.processName == context.packageName }
                ?: return unknown
            mapOf(
                "reason" to classify(record.reason),
                "rawReasonCode" to record.reason,
                "description" to record.description,
                "exitedAtMs" to record.timestamp,
            )
        } catch (_: Exception) {
            unknown
        }
    }

    // 시스템 코드 > Dart PreviousProcessExitReason 이름 (API 33 전용 상수는 숫자로 비교)
    private fun classify(reasonCode: Int): String = when (reasonCode) {
        ApplicationExitInfo.REASON_LOW_MEMORY,
        ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "lowMemory"
        ApplicationExitInfo.REASON_CRASH,
        ApplicationExitInfo.REASON_CRASH_NATIVE,
        ApplicationExitInfo.REASON_ANR,
        ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "crash"
        ApplicationExitInfo.REASON_USER_REQUESTED,
        ApplicationExitInfo.REASON_USER_STOPPED,
        ApplicationExitInfo.REASON_PERMISSION_CHANGE -> "userRequested"
        REASON_PACKAGE_STATE_CHANGE, REASON_PACKAGE_UPDATED -> "packageUpdated"
        else -> "other"
    }

    // ApplicationExitInfo.REASON_PACKAGE_STATE_CHANGE·REASON_PACKAGE_UPDATED (API 33)
    private const val REASON_PACKAGE_STATE_CHANGE = 15
    private const val REASON_PACKAGE_UPDATED = 16
}
