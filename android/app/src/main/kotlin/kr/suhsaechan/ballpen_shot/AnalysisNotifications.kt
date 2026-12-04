package kr.suhsaechan.ballpen_shot

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * 분석 알림 2종: 진행(포그라운드 서비스, 취소 버튼), 완료(앱이 뒤에 있을 때 한 번) (#152)
 * 문구는 Dart AnalysisContinuationTexts 원본을 채널로 받음
 */
object AnalysisNotifications {
    const val PROGRESS_NOTIFICATION_ID = 1520
    private const val COMPLETION_NOTIFICATION_ID = 1521
    // 진행 채널: 소리·진동 없음, 완료 채널: 기본 중요도
    private const val PROGRESS_CHANNEL_ID = "analysis_progress"
    private const val COMPLETION_CHANNEL_ID = "analysis_completion"
    private const val PROGRESS_CHANNEL_NAME = "분석 진행"
    private const val COMPLETION_CHANNEL_NAME = "분석 완료"
    private const val MAX_PERCENT = 100

    /** 알림 채널 2개 만들기 (Android 8 이상, 이미 있으면 그대로) */
    fun createChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val notificationManager = context.getSystemService(NotificationManager::class.java)
        notificationManager.createNotificationChannel(
            NotificationChannel(
                PROGRESS_CHANNEL_ID,
                PROGRESS_CHANNEL_NAME,
                NotificationManager.IMPORTANCE_LOW,
            ),
        )
        notificationManager.createNotificationChannel(
            NotificationChannel(
                COMPLETION_CHANNEL_ID,
                COMPLETION_CHANNEL_NAME,
                NotificationManager.IMPORTANCE_DEFAULT,
            ),
        )
    }

    /** 진행 알림: 제목(분석 중 2/5) + 한 줄(57%) + 진행 막대 + 취소 버튼, 누르면 앱 열기 */
    fun buildProgress(context: Context, progress: AnalysisProgressNotice): Notification {
        val cancelIntent = Intent(context, AnalysisContinuationService::class.java)
            .setAction(AnalysisContinuationService.ACTION_CANCEL)
        val cancelPendingIntent = PendingIntent.getService(
            context,
            0,
            cancelIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        @Suppress("DEPRECATION")
        val cancelAction = Notification.Action.Builder(
            R.drawable.ic_stat_analysis,
            progress.cancelLabel,
            cancelPendingIntent,
        ).build()
        return createBuilder(context, PROGRESS_CHANNEL_ID)
            .setContentTitle(progress.title)
            .setContentText(progress.detail)
            .setProgress(MAX_PERCENT, progress.percent, false)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(createOpenAppIntent(context))
            .addAction(cancelAction)
            .build()
    }

    /** 완료 알림 한 건 (권한 확인은 Dart 쪽), 누르면 앱 열기 */
    fun showCompletion(context: Context, title: String, detail: String?) {
        val builder = createBuilder(context, COMPLETION_CHANNEL_ID)
            .setContentTitle(title)
            .setAutoCancel(true)
            .setContentIntent(createOpenAppIntent(context))
        if (detail != null) builder.setContentText(detail)
        context.getSystemService(NotificationManager::class.java)
            .notify(COMPLETION_NOTIFICATION_ID, builder.build())
    }

    /** 진행 알림 내용만 바꾸기 (같은 번호로 다시 올림) */
    fun updateProgress(context: Context, progress: AnalysisProgressNotice) {
        context.getSystemService(NotificationManager::class.java)
            .notify(PROGRESS_NOTIFICATION_ID, buildProgress(context, progress))
    }

    private fun createBuilder(context: Context, channelId: String): Notification.Builder {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        return builder.setSmallIcon(R.drawable.ic_stat_analysis)
    }

    private fun createOpenAppIntent(context: Context): PendingIntent {
        val launchIntent = Intent(context, MainActivity::class.java)
            .setFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        return PendingIntent.getActivity(
            context,
            0,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}

/** 진행 알림 내용: 제목, 한 줄, 진행률(0..100), 취소 버튼 문구 */
data class AnalysisProgressNotice(
    val title: String,
    val detail: String,
    val percent: Int,
    val cancelLabel: String,
)
