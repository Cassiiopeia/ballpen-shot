package kr.suhsaechan.ballpen_shot

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * 공유받은 영상 채널 (#332): 인텐트 > 앱 캐시로 복사 > Dart 가 가져감
 * 채널 이름·메서드·키는 lib/features/home/data/method_channel_shared_video_inbox.dart 와 같아야 함
 */
class SharedVideoChannel(context: Context) {
    private val copier = SharedVideoCopier(context.applicationContext)
    private val mainHandler = Handler(Looper.getMainLooper())
    // 복사는 한 번에 하나 (연달아 공유해도 받은 순서 유지)
    private val copyExecutor = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null

    // 아래 상태는 메인 스레드에서만 읽고 씀
    private val pendingBatches = mutableListOf<Map<String, Any>>()
    private var copyingCount = 0
    // 0..100, 크기를 모르면 null
    private var copyPercent: Int? = null

    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, CHANNEL_NAME).apply {
            setMethodCallHandler { call, result ->
                if (call.method == TAKE_STATE_METHOD) result.success(takeState()) else result.notImplemented()
            }
        }
    }

    fun unregister() {
        channel?.setMethodCallHandler(null)
        channel = null
    }

    /** 공유 주소가 실린 인텐트면 복사 시작 (최근 앱 목록에서 다시 연 인텐트는 제외) */
    @Suppress("DEPRECATION")
    fun receive(intent: Intent) {
        val videoUris = intent.getParcelableArrayListExtra<Uri>(EXTRA_SHARED_VIDEO_URIS) ?: return
        intent.removeExtra(EXTRA_SHARED_VIDEO_URIS)
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        if (videoUris.isEmpty()) return
        copyingCount++
        copyPercent = null
        notifyChanged()
        copyExecutor.execute { copyAll(videoUris) }
    }

    /** 복사 스레드: 진행률 알림 > 묶음 결과를 대기 목록에 */
    private fun copyAll(videoUris: List<Uri>) {
        var batch = mapOf<String, Any>(KEY_FAILED_COUNT to videoUris.size)
        try {
            val copyResult = copier.copy(videoUris) { percent ->
                mainHandler.post {
                    copyPercent = percent
                    notifyChanged()
                }
            }
            batch = mapOf(
                KEY_VIDEO_PATHS to copyResult.videoPaths,
                KEY_REJECTED_COUNT to copyResult.rejectedCount,
                KEY_FAILED_COUNT to copyResult.failedCount,
            )
        } catch (error: RuntimeException) {
            Log.w(LOG_TAG, "[shared video] copy failed : ${error.javaClass.simpleName}")
        } finally {
            mainHandler.post {
                pendingBatches.add(batch)
                copyingCount--
                notifyChanged()
            }
        }
    }

    private fun takeState(): Map<String, Any?> {
        val state = mapOf(
            KEY_IS_COPYING to (copyingCount > 0),
            KEY_COPY_PERCENT to copyPercent,
            KEY_BATCHES to pendingBatches.toList(),
        )
        pendingBatches.clear()
        return state
    }

    private fun notifyChanged() {
        channel?.invokeMethod(CHANGED_EVENT, null)
    }

    companion object {
        // ShareReceiverActivity > MainActivity: 공유받은 영상 주소 목록
        const val EXTRA_SHARED_VIDEO_URIS = "kr.suhsaechan.ballpen_shot.SHARED_VIDEO_URIS"
        private const val LOG_TAG = "BallpenShot"
        private const val CHANNEL_NAME = "kr.suhsaechan.ballpen_shot/shared_video"
        private const val TAKE_STATE_METHOD = "takeState"
        private const val CHANGED_EVENT = "changed"
        private const val KEY_IS_COPYING = "isCopying"
        private const val KEY_COPY_PERCENT = "copyPercent"
        private const val KEY_BATCHES = "batches"
        private const val KEY_VIDEO_PATHS = "videoPaths"
        private const val KEY_REJECTED_COUNT = "rejectedCount"
        private const val KEY_FAILED_COUNT = "failedCount"
    }
}
