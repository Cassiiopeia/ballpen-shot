package kr.suhsaechan.ballpen_shot

import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.Process
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * 영상 프레임 순차 읽기 채널 (#197): readFrames, releaseVideo (이름·인자는 native_sequential_frame_reader.dart 와 같아야 함)
 * 영상마다 전용 스레드 1개에 상주 세션, 최대 2개(요청 maximumSessionCount 로 1~2, #223 메모리 예산 등급), 30초 쉬면 닫음
 */
object VideoFrameReaderChannel {
    private const val CHANNEL_NAME = "kr.suhsaechan.ballpen_shot/video_frame_reader"
    private const val READ_FRAMES_METHOD = "readFrames"
    private const val RELEASE_VIDEO_METHOD = "releaseVideo"
    // 실패 코드: 앱은 이 코드면 썸네일 경로로 대체
    private const val READ_FAILED_CODE = "read_failed"
    // 세션 상한 기본·허용 범위 (요청 인자가 없거나 범위 밖이면 기본)
    private const val DEFAULT_MAXIMUM_SESSION_COUNT = 2
    private val ALLOWED_SESSION_COUNT_RANGE = 1..2
    private const val IDLE_RELEASE_MILLISECONDS = 30_000L

    private val mainHandler = Handler(Looper.getMainLooper())
    // 영상 경로 > 세션 자리 (메인 스레드에서만 접근, 삽입 순 = 최근 사용 순)
    private val sessionSlotByPath = LinkedHashMap<String, SessionSlot>()

    /** 세션 1개 자리: 전용 스레드, 첫 요청 때 만드는 디코더 세션 */
    private class SessionSlot(val videoPath: String) {
        val thread = HandlerThread("VideoFrameReader", Process.THREAD_PRIORITY_DISPLAY).apply { start() }
        val handler = Handler(thread.looper)
        // 세션 스레드에서만 접근
        var session: SequentialFrameSession? = null
        val idleRelease = Runnable { closeSlot(videoPath) }
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler { call, result ->
            when (call.method) {
                READ_FRAMES_METHOD -> readFrames(call, result)
                RELEASE_VIDEO_METHOD -> {
                    call.argument<String>("videoPath")?.let { closeSlot(it) }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** 요청 해석 > 세션 스레드에서 읽기 > 메인 스레드로 결과 (실패는 read_failed) */
    private fun readFrames(call: MethodCall, result: MethodChannel.Result) {
        val videoPath = call.argument<String>("videoPath")
        val request = try {
            parseRequest(call)
        } catch (error: Exception) {
            result.error(READ_FAILED_CODE, "bad request: ${error.message}", null)
            return
        }
        if (videoPath == null) {
            result.error(READ_FAILED_CODE, "videoPath missing", null)
            return
        }
        val slot = slotFor(videoPath, parseSessionCount(call))
        mainHandler.removeCallbacks(slot.idleRelease)
        slot.handler.post {
            try {
                val session = slot.session ?: SequentialFrameSession(videoPath).also { slot.session = it }
                val frameResult = session.readFrames(request)
                val reply = mapOf(
                    "width" to frameResult.displayWidth,
                    "height" to frameResult.displayHeight,
                    "isCropped" to frameResult.isCropped,
                    "frames" to frameResult.frames,
                )
                mainHandler.post {
                    scheduleIdleRelease(slot)
                    result.success(reply)
                }
            } catch (error: Throwable) {
                // 실패한 세션은 버림 (다음 요청은 새로 열거나 앱이 대체 경로로 감)
                slot.session?.let { failed -> runCatching { failed.release() } }
                slot.session = null
                mainHandler.post {
                    scheduleIdleRelease(slot)
                    result.error(READ_FAILED_CODE, "${error.javaClass.simpleName}: ${error.message}", null)
                }
            }
        }
    }

    private fun parseRequest(call: MethodCall): FrameReadRequest {
        val timestamps = call.argument<List<Number>>("timestampsMicroseconds")!!
        val crop = call.argument<Map<String, Number>>("cropRegion")?.let {
            PixelRect(it["left"]!!.toInt(), it["top"]!!.toInt(), it["width"]!!.toInt(), it["height"]!!.toInt())
        }
        require(timestamps.isNotEmpty()) { "no timestamps" }
        return FrameReadRequest(
            timestampsMicroseconds = LongArray(timestamps.size) { timestamps[it].toLong() },
            outputWidth = call.argument<Number>("outputWidth")!!.toInt(),
            outputHeight = call.argument<Number>("outputHeight")!!.toInt(),
            pixelFormat = FramePixelFormat.fromName(call.argument<String>("pixelFormat")!!),
            cropRegion = crop,
        )
    }

    /** 요청 세션 상한 (없거나 허용 범위 밖이면 기본 2) */
    private fun parseSessionCount(call: MethodCall): Int {
        val requested = call.argument<Number>("maximumSessionCount")?.toInt()
        return if (requested != null && requested in ALLOWED_SESSION_COUNT_RANGE) requested else DEFAULT_MAXIMUM_SESSION_COUNT
    }

    /** 경로의 세션 자리 (없으면 만들고, 상한을 넘으면 이 경로 말고 오래 안 쓴 자리부터 닫음) */
    private fun slotFor(videoPath: String, maximumSessionCount: Int): SessionSlot {
        val existing = sessionSlotByPath.remove(videoPath)
        // 등급이 내려가 상한이 줄면 다른 경로 세션부터 닫음 (지금 경로는 유지)
        val reservedCount = 1
        while (sessionSlotByPath.isNotEmpty() && sessionSlotByPath.size + reservedCount > maximumSessionCount) {
            closeSlot(sessionSlotByPath.keys.first())
        }
        return (existing ?: SessionSlot(videoPath)).also { sessionSlotByPath[videoPath] = it }
    }

    private fun scheduleIdleRelease(slot: SessionSlot) {
        if (sessionSlotByPath[slot.videoPath] !== slot) return
        mainHandler.removeCallbacks(slot.idleRelease)
        mainHandler.postDelayed(slot.idleRelease, IDLE_RELEASE_MILLISECONDS)
    }

    /** 자리 닫기: 목록에서 빼고, 세션 스레드에서 디코더 해제 뒤 스레드 종료 (진행 중 요청은 끝난 뒤) */
    private fun closeSlot(videoPath: String) {
        val slot = sessionSlotByPath.remove(videoPath) ?: return
        mainHandler.removeCallbacks(slot.idleRelease)
        slot.handler.post {
            slot.session?.let { runCatching { it.release() } }
            slot.session = null
            slot.thread.quitSafely()
        }
    }
}
