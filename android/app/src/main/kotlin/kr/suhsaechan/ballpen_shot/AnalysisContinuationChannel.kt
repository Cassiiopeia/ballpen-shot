package kr.suhsaechan.ballpen_shot

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * 앱 밖 분석 채널 (#152): 이어 가기 시작·갱신·끝내기, 완료 알림, 알림 권한 읽기·요청
 * 채널 이름·메서드는 lib/core/config/native_channel_names.dart, method_channel_analysis_continuation_platform.dart, notification_access.dart 와 같아야 함
 */
class AnalysisContinuationChannel(private val activity: Activity) {
    private var pendingPermissionResult: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) {
        val channel = MethodChannel(messenger, CHANNEL_NAME)
        channel.setMethodCallHandler(::onMethodCall)
        activeChannel = channel
        AnalysisNotifications.createChannels(activity)
    }

    fun unregister() {
        activeChannel = null
        AnalysisContinuationService.stop(activity)
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startContinuation" -> result.success(startContinuation(call))
            "updateContinuation" -> {
                AnalysisContinuationService.activeService?.update(readNotice(call))
                result.success(null)
            }
            "stopContinuation" -> {
                AnalysisContinuationService.stop(activity)
                result.success(null)
            }
            "showCompletionNotification" -> {
                AnalysisNotifications.showCompletion(
                    activity,
                    call.argument<String>("title") ?: "",
                    call.argument<String>("detail"),
                )
                result.success(null)
            }
            "readNotificationStatus" -> result.success(readNotificationStatus())
            "requestNotificationPermission" -> requestNotificationPermission(result)
            else -> result.notImplemented()
        }
    }

    /**
     * 시작 조건 3개(서비스 있는 빌드, 알림 권한, 절전 모드 아님) > 포그라운드 서비스 시작
     * 결과 {mode: 방식 이름, reason: 못 이어 가는 사유 (#281, 이어 가면 null)}, 사유 이름은 Dart AnalysisContinuationStartResult 와 같음
     */
    private fun startContinuation(call: MethodCall): Map<String, String?> {
        if (!AnalysisContinuationService.isDeclared(activity)) return unavailable("serviceNotDeclared")
        if (readNotificationStatus() != STATUS_GRANTED) return unavailable("notificationNotGranted")
        val powerManager = activity.getSystemService(PowerManager::class.java)
        if (powerManager.isPowerSaveMode) return unavailable("powerSaveMode")
        return try {
            AnalysisContinuationService.start(activity, readNotice(call))
            mapOf(RESULT_MODE to MODE_CONTINUED, RESULT_REASON to null)
        } catch (error: RuntimeException) {
            // Android 12 이상 뒤에서 시작 금지 등
            unavailable("startRejected:${error.javaClass.simpleName}")
        }
    }

    private fun unavailable(reason: String) = mapOf(RESULT_MODE to MODE_UNAVAILABLE, RESULT_REASON to reason)

    /** 알림 상태: 켜짐 granted, Android 13 이상 미허용 notDetermined(요청 기록으로 Dart가 나눔), 12 이하 꺼짐 denied */
    private fun readNotificationStatus(): String {
        val notificationManager = activity.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val isPermissionGranted = activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
            return if (isPermissionGranted && notificationManager.areNotificationsEnabled()) {
                STATUS_GRANTED
            } else if (isPermissionGranted) {
                STATUS_DENIED
            } else {
                STATUS_NOT_DETERMINED
            }
        }
        return if (notificationManager.areNotificationsEnabled()) STATUS_GRANTED else STATUS_DENIED
    }

    /** Android 13 이상만 OS 요청 창, 그 아래는 현재 상태 그대로 */
    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU || readNotificationStatus() == STATUS_GRANTED) {
            result.success(readNotificationStatus())
            return
        }
        pendingPermissionResult?.success(readNotificationStatus())
        pendingPermissionResult = result
        activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), PERMISSION_REQUEST_CODE)
    }

    /** MainActivity.onRequestPermissionsResult 에서 전달 (이 채널 요청이면 true) */
    fun onRequestPermissionsResult(requestCode: Int): Boolean {
        if (requestCode != PERMISSION_REQUEST_CODE) return false
        pendingPermissionResult?.success(readNotificationStatus())
        pendingPermissionResult = null
        return true
    }

    private fun readNotice(call: MethodCall) = AnalysisProgressNotice(
        title = call.argument<String>("title") ?: "",
        detail = call.argument<String>("detail") ?: "",
        percent = call.argument<Int>("percent") ?: 0,
        cancelLabel = call.argument<String>("cancelLabel") ?: "",
    )

    companion object {
        const val CHANNEL_NAME = "kr.suhsaechan.ballpen_shot/analysis_continuation"
        // Dart AnalysisContinuationEvent 이름
        const val EVENT_CANCEL_REQUESTED = "cancelRequested"
        const val EVENT_CONTINUATION_ENDED = "continuationEnded"
        // 시작 결과 키 (Dart method_channel_analysis_continuation_platform.dart 와 같음)
        private const val RESULT_MODE = "mode"
        private const val RESULT_REASON = "reason"
        // Dart AnalysisContinuationMode 이름
        private const val MODE_CONTINUED = "continued"
        private const val MODE_UNAVAILABLE = "unavailable"
        // Dart PlatformNotificationAccess 상태 값
        private const val STATUS_GRANTED = "granted"
        private const val STATUS_DENIED = "denied"
        private const val STATUS_NOT_DETERMINED = "notDetermined"
        private const val PERMISSION_REQUEST_CODE = 1520

        // 엔진에 붙은 채널 (서비스가 Dart로 사건을 보낼 곳, 엔진이 없으면 null)
        private var activeChannel: MethodChannel? = null

        /** 서비스 > Dart 사건 + 사유 (메인 스레드에서 보냄, 사유 없으면 null) */
        fun notifyDart(eventName: String, reason: String? = null) {
            Handler(Looper.getMainLooper()).post {
                activeChannel?.invokeMethod(eventName, reason)
            }
        }
    }
}
