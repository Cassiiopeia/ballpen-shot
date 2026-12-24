package ch.waio.pro_video_editor.src.features.render.helpers

import android.content.Context
import android.media.MediaExtractor
import android.media.MediaFormat
import androidx.media3.common.GlObjectsProvider
import androidx.media3.common.GlTextureInfo
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.GlEffect
import androidx.media3.effect.GlShaderProgram
import java.util.concurrent.Executor

/**
 * ballpen-shot (#533): 구간의 첫 프레임을 구간 끝까지 원본 프레임 격자마다 반복 (멈춘 화면)
 * 속도 늘리기는 프레임 수가 그대로라 영상 1장 + 무음이 남음
 * [holdEndUs] 출력 타임라인에서 구간이 끝나는 시각
 * [framePeriodUs] 원본 프레임 간격 (겹침 그림 격자와 같아야 장마다 선이 나아감, #532)
 */
@UnstableApi
class HoldFirstFrameEffect(
    private val holdDurationUs: Long,
    private val holdEndUs: Long,
    private val framePeriodUs: Double,
) : GlEffect {
    override fun toGlShaderProgram(context: Context, useHdr: Boolean): GlShaderProgram =
        HoldFirstFrameShaderProgram(holdEndUs, framePeriodUs)

    // 구간 길이 = 유지 시간 (출력 타임라인 계산용)
    override fun getDurationAfterEffectApplied(durationUs: Long): Long = holdDurationUs
}

// 배속한 소리는 끝 40ms 가량이 빠짐 > 영상도 그만큼 먼저 끝냄 (소리와 영상 길이 차 20ms 안)
private const val AUDIO_TAIL_LOSS_US = 40_000L

/** 입력 텍스처를 그대로 여러 번 내보냄 (그리기 없음, 다음 단계가 반납하면 다음 장) */
@UnstableApi
private class HoldFirstFrameShaderProgram(
    private val holdEndUs: Long,
    private val framePeriodUs: Double,
) : GlShaderProgram {
    private var inputListener: GlShaderProgram.InputListener = object : GlShaderProgram.InputListener {}
    private var outputListener: GlShaderProgram.OutputListener = object : GlShaderProgram.OutputListener {}

    // 반복 중인 입력 텍스처 (반복이 끝나면 null)
    private var heldTexture: GlTextureInfo? = null
    private var firstTimeUs = 0L
    private var firstGridFrame = 0L
    private var frameCount = 0
    private var emittedCount = 0
    private var hasTakenFrame = false
    private var isStreamEndPending = false

    override fun setInputListener(inputListener: GlShaderProgram.InputListener) {
        this.inputListener = inputListener
        inputListener.onReadyToAcceptInputFrame()
    }

    override fun setOutputListener(outputListener: GlShaderProgram.OutputListener) {
        this.outputListener = outputListener
    }

    override fun setErrorListener(executor: Executor, errorListener: GlShaderProgram.ErrorListener) = Unit

    override fun queueInputFrame(
        glObjectsProvider: GlObjectsProvider,
        inputTexture: GlTextureInfo,
        presentationTimeUs: Long,
    ) {
        // 첫 프레임만 사용, 뒤 프레임은 바로 반납
        if (hasTakenFrame) {
            releaseInput(inputTexture)
            return
        }
        hasTakenFrame = true
        heldTexture = inputTexture
        firstTimeUs = presentationTimeUs
        firstGridFrame = Math.round(presentationTimeUs / framePeriodUs)
        // 첫 장 + 구간 끝 반 프레임 앞까지의 격자 시각
        frameCount = (Math.round((holdEndUs - AUDIO_TAIL_LOSS_US) / framePeriodUs) - firstGridFrame)
            .toInt().coerceAtLeast(1)
        emittedCount = 0
        emitNextFrame()
    }

    override fun releaseOutputFrame(outputTexture: GlTextureInfo) {
        val texture = heldTexture ?: return
        if (emittedCount < frameCount) {
            emitNextFrame()
            return
        }
        heldTexture = null
        releaseInput(texture)
        if (isStreamEndPending) endStream()
    }

    override fun signalEndOfCurrentInputStream() {
        if (heldTexture != null) {
            isStreamEndPending = true
        } else {
            endStream()
        }
    }

    override fun flush() {
        reset()
        inputListener.onFlush()
        inputListener.onReadyToAcceptInputFrame()
    }

    override fun release() = reset()

    // 첫 장은 입력 시각, 뒤는 프레임 격자 시각
    private fun emitNextFrame() {
        val texture = heldTexture ?: return
        val timeUs = if (emittedCount == 0) {
            firstTimeUs
        } else {
            Math.round((firstGridFrame + emittedCount) * framePeriodUs)
        }
        emittedCount++
        outputListener.onOutputFrameAvailable(texture, timeUs)
    }

    private fun releaseInput(texture: GlTextureInfo) {
        inputListener.onInputFrameProcessed(texture)
        inputListener.onReadyToAcceptInputFrame()
    }

    private fun endStream() {
        reset()
        outputListener.onCurrentOutputStreamEnded()
    }

    private fun reset() {
        heldTexture = null
        hasTakenFrame = false
        isStreamEndPending = false
    }
}

/** 영상 프레임 간격(µs): 트랙의 프레임률, 읽지 못하면 30fps */
fun readFramePeriodUs(inputPath: String): Double {
    val extractor = MediaExtractor()
    val framesPerSecond = try {
        extractor.setDataSource(inputPath)
        (0 until extractor.trackCount)
            .map(extractor::getTrackFormat)
            .firstOrNull { it.getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true }
            ?.takeIf { it.containsKey(MediaFormat.KEY_FRAME_RATE) }
            ?.let { format ->
                runCatching { format.getInteger(MediaFormat.KEY_FRAME_RATE).toDouble() }
                    .getOrElse { format.getFloat(MediaFormat.KEY_FRAME_RATE).toDouble() }
            }
    } catch (error: Exception) {
        null
    } finally {
        extractor.release()
    }
    return 1_000_000.0 / (framesPerSecond?.takeIf { it > 0 } ?: 30.0)
}

// ballpen-shot (#781): 영상 트랙의 마지막 프레임 시각 (못 읽으면 null)
fun readLastFramePtsUs(inputPath: String): Long? {
    val extractor = MediaExtractor()
    return try {
        extractor.setDataSource(inputPath)
        val videoTrack = (0 until extractor.trackCount).first {
            extractor.getTrackFormat(it)
                .getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true
        }
        extractor.selectTrack(videoTrack)
        // 마지막 키프레임부터 끝까지 (B 프레임은 저장 순서와 시각 순서가 다름)
        extractor.seekTo(Long.MAX_VALUE, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
        var lastPtsUs = -1L
        while (extractor.sampleTime >= 0) {
            lastPtsUs = maxOf(lastPtsUs, extractor.sampleTime)
            if (!extractor.advance()) break
        }
        lastPtsUs.takeIf { it >= 0 }
    } catch (error: Exception) {
        null
    } finally {
        extractor.release()
    }
}
