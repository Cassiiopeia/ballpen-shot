package kr.suhsaechan.ballpen_shot

import android.app.Service
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

/**
 * 앱 밖 분석 포그라운드 서비스 (#152): 진행 알림 유지 + 화면 꺼짐에도 CPU 유지, 분석 자체는 Flutter 엔진(isolate)이 함
 * 종류: Android 15 이상 mediaProcessing, 14 dataSync (둘 다 24시간 중 6시간 제한 > onTimeout 에서 Dart에 알리고 끝냄)
 */
class AnalysisContinuationService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_CANCEL -> {
                // 알림의 취소 버튼 > Dart가 분석을 모두 취소하고 stopContinuation 으로 서비스를 끝냄
                AnalysisContinuationChannel.notifyDart(AnalysisContinuationChannel.EVENT_CANCEL_REQUESTED)
                return START_NOT_STICKY
            }
            else -> startInForeground(intent)
        }
        return START_NOT_STICKY
    }

    /** 포그라운드 시작 (실패하면 Dart에 이어 가기 끝남과 예외 이름을 알리고 서비스 종료) */
    private fun startInForeground(intent: Intent?) {
        val notice = pendingNotice ?: AnalysisProgressNotice("", "", 0, "")
        val notification = AnalysisNotifications.buildProgress(this, notice)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(AnalysisNotifications.PROGRESS_NOTIFICATION_ID, notification, resolveServiceType())
            } else {
                startForeground(AnalysisNotifications.PROGRESS_NOTIFICATION_ID, notification)
            }
        } catch (error: RuntimeException) {
            isStartPending = false
            shouldStopAfterStart = false
            AnalysisContinuationChannel.notifyDart(
                AnalysisContinuationChannel.EVENT_CONTINUATION_ENDED,
                "startForegroundFailed:${error.javaClass.simpleName}",
            )
            stopSelf()
            return
        }
        isStartPending = false
        activeService = this
        refreshWakeLock()
        // 시작 전에 끝내기 요청이 왔으면 포그라운드 진입 뒤 바로 끝냄 (startForeground 누락 오류 방지)
        if (shouldStopAfterStart) {
            shouldStopAfterStart = false
            stopSelf()
        }
    }

    /** 진행 갱신: 알림 내용 바꾸기 > CPU 유지 시간 연장 */
    fun update(notice: AnalysisProgressNotice) {
        AnalysisNotifications.updateProgress(this, notice)
        refreshWakeLock()
    }

    /** 화면이 꺼져도 분석이 멈추지 않게 CPU 유지 (진행이 멈춰도 일정 시간 뒤 스스로 풀림) */
    private fun refreshWakeLock() {
        val lock = wakeLock ?: getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, WAKE_LOCK_TAG)
            .also {
                it.setReferenceCounted(false)
                wakeLock = it
            }
        lock.acquire(WAKE_LOCK_TIMEOUT_MILLISECONDS)
    }

    // Android 15 이상 시간 제한 도달 (mediaProcessing·dataSync 공통 6시간)
    override fun onTimeout(startId: Int, fgsType: Int) {
        AnalysisContinuationChannel.notifyDart(AnalysisContinuationChannel.EVENT_CONTINUATION_ENDED, "timeout")
        stopSelf()
    }

    // 최근 앱에서 밀어 닫으면 Flutter 엔진도 끝나 분석이 이어질 수 없음 (다음 실행 때 끝나지 않은 샷부터 다시)
    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
    }

    override fun onDestroy() {
        if (activeService === this) activeService = null
        wakeLock?.takeIf { it.isHeld }?.release()
        wakeLock = null
        super.onDestroy()
    }

    private fun resolveServiceType(): Int = when {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM ->
            ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROCESSING
        else -> ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
    }

    companion object {
        const val ACTION_CANCEL = "kr.suhsaechan.ballpen_shot.action.CANCEL_ANALYSIS"
        private const val WAKE_LOCK_TAG = "ballpen_shot:analysis"
        // 진행 갱신 없이 CPU를 붙잡는 최대 시간 (10분, 갱신마다 연장)
        private const val WAKE_LOCK_TIMEOUT_MILLISECONDS = 10 * 60 * 1000L

        // 실행 중인 서비스 (같은 프로세스, 메인 스레드에서만 읽고 씀)
        var activeService: AnalysisContinuationService? = null
            private set
        // 시작 직후 첫 알림 내용 (onStartCommand 전에 채움)
        private var pendingNotice: AnalysisProgressNotice? = null
        // 시작 요청 후 startForeground 전인지, 그 사이 끝내기 요청이 왔는지
        private var isStartPending = false
        private var shouldStopAfterStart = false

        /** 이 빌드 매니페스트에 서비스가 있는지 (지금은 모든 빌드에 있음, 덧씌움 매니페스트로 빼는 빌드 대비 가드) */
        fun isDeclared(context: Context): Boolean {
            val component = ComponentName(context, AnalysisContinuationService::class.java)
            return try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    context.packageManager.getServiceInfo(component, PackageManager.ComponentInfoFlags.of(0))
                } else {
                    @Suppress("DEPRECATION")
                    context.packageManager.getServiceInfo(component, 0)
                }
                true
            } catch (error: PackageManager.NameNotFoundException) {
                false
            }
        }

        /** 시작 요청: 첫 알림 내용 > startForegroundService (앱이 앞에 있을 때만 호출) */
        fun start(context: Context, notice: AnalysisProgressNotice) {
            pendingNotice = notice
            shouldStopAfterStart = false
            val intent = Intent(context, AnalysisContinuationService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
            isStartPending = true
        }

        /** 끝내기: 서비스 없는 빌드는 건너뜀, 실행 중이면 바로, 시작 대기 중이면 포그라운드 진입 뒤 */
        fun stop(context: Context) {
            pendingNotice = null
            if (!isDeclared(context)) return
            if (activeService == null && isStartPending) {
                shouldStopAfterStart = true
                return
            }
            context.stopService(Intent(context, AnalysisContinuationService::class.java))
        }
    }
}
