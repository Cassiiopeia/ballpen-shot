package kr.suhsaechan.ballpen_shot

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import java.util.TreeMap

/** 프레임 읽기 요청: 시각(마이크로초, 요청 순서), 목표 크기(contain), 화소 형식, 표시 화면 영역(없으면 전체) */
class FrameReadRequest(
    val timestampsMicroseconds: LongArray,
    val outputWidth: Int,
    val outputHeight: Int,
    val pixelFormat: FramePixelFormat,
    val cropRegion: PixelRect?,
)

/** 읽은 프레임: 표시 화면 크기, 영역을 잘랐는지, 요청 순서 화소 */
class FrameReadResult(val displayWidth: Int, val displayHeight: Int, val isCropped: Boolean, val frames: List<ByteArray>)

/**
 * 영상 1개 상주 순차 디코더 (#197): 호출 사이 디코더 유지, 앞으로만 디코드, 한 세션 스레드에서만 호출
 * 지금 위치 뒤 가까우면 이어서, 지난 프레임이거나 다음 GOP 가 멀면(2초) 키프레임으로 이동
 */
class SequentialFrameSession(private val videoPath: String) {
    private val sampleIndex = VideoSampleIndex.scan(videoPath)
    private val extractor = MediaExtractor()
    private val renderer = GlFrameRenderer()
    private val codec: MediaCodec
    private val bufferInfo = MediaCodec.BufferInfo()
    // 마지막으로 꺼낸 출력 프레임 시각 (이동 직후는 키프레임 바로 앞)
    private var lastOutputTime = Long.MIN_VALUE
    private var isInputEnded = false
    private var isOutputEnded = false
    private var hasPosition = false

    init {
        renderer.colorTransfer = sampleIndex.colorTransfer
        try {
            extractor.setDataSource(videoPath)
            extractor.selectTrack(sampleIndex.trackIndex)
            codec = createStartedCodec()
        } catch (error: Exception) {
            extractor.release()
            renderer.release()
            throw error
        }
    }

    /** 요청 시각 > 가장 가까운 표본 > 순차 디코드로 그 프레임만 그려 읽기 (못 읽은 프레임이 있으면 실패) */
    fun readFrames(request: FrameReadRequest): FrameReadResult {
        // 표본 시각 > 그 프레임을 바라는 요청 번호들 (같은 프레임 여러 번 요청 가능)
        val requestPositionsByTime = TreeMap<Long, MutableList<Int>>()
        request.timestampsMicroseconds.forEachIndexed { position, timeMicroseconds ->
            requestPositionsByTime.getOrPut(sampleIndex.closestPresentationTime(timeMicroseconds)) { mutableListOf() }
                .add(position)
        }
        val renderSize = renderSizeOf(request.outputWidth, request.outputHeight)
        val displayWidth = FramePixelPacker.displayWidth(renderSize.first, renderSize.second, sampleIndex.rotationDegrees)
        val displayHeight = FramePixelPacker.displayHeight(renderSize.first, renderSize.second, sampleIndex.rotationDegrees)
        // 영역이 화면 밖이면 자르지 않고 전체를 넘김 (앱 쪽 자르기가 기존과 같은 오류를 냄)
        val cropRegion = request.cropRegion?.takeIf { isInside(it, displayWidth, displayHeight) }
        val packRegion = cropRegion ?: PixelRect(0, 0, displayWidth, displayHeight)
        val frames = arrayOfNulls<ByteArray>(request.timestampsMicroseconds.size)
        // 필요한 화소만 읽기: 표시 영역에 해당하는 회전 전 사각형
        val sourceRect = FramePixelPacker.sourceRectOf(
            packRegion, renderSize.first, renderSize.second, sampleIndex.rotationDegrees,
        )

        decodeTargets(requestPositionsByTime.navigableKeySet().toSortedSet()) { claimedTimes ->
            val rgba = renderer.readFrame(renderSize.first, renderSize.second, sourceRect)
            val packed = FramePixelPacker.packAll(
                rgba, sourceRect.width, sourceRect.height, sampleIndex.rotationDegrees, request.pixelFormat,
            )
            for (claimedTime in claimedTimes) {
                for (position in requestPositionsByTime.getValue(claimedTime)) frames[position] = packed
            }
        }
        return FrameReadResult(displayWidth, displayHeight, cropRegion != null, frames.map { it!! })
    }

    fun release() {
        try {
            codec.stop()
        } catch (_: Exception) {
            // 이미 멈췄거나 오류 상태인 디코더는 해제만
        }
        codec.release()
        renderer.release()
        extractor.release()
    }

    /** 남은 목표 시각을 모두 그릴 때까지 디코드 (출력마다 목표면 onTarget 에 그 프레임이 맡은 목표 시각들) */
    private fun decodeTargets(pendingTimes: java.util.SortedSet<Long>, onTarget: (List<Long>) -> Unit) {
        val firstTarget = pendingTimes.first()
        if (shouldSeekBefore(firstTarget)) seekTo(firstTarget)
        var lastProgressAt = System.currentTimeMillis()
        while (pendingTimes.isNotEmpty()) {
            var hasProgressed = false
            while (pendingTimes.isNotEmpty()) {
                val outputIndex = codec.dequeueOutputBuffer(bufferInfo, 0L)
                if (outputIndex < 0) break
                hasProgressed = true
                handleOutput(outputIndex, pendingTimes, onTarget)
            }
            if (pendingTimes.isEmpty()) break
            check(!isOutputEnded) { "stream ended with ${pendingTimes.size} frames left" }
            while (feedOneInput()) hasProgressed = true
            if (hasProgressed) {
                lastProgressAt = System.currentTimeMillis()
                continue
            }
            val outputIndex = codec.dequeueOutputBuffer(bufferInfo, DEQUEUE_TIMEOUT_MICROSECONDS)
            if (outputIndex >= 0) {
                lastProgressAt = System.currentTimeMillis()
                handleOutput(outputIndex, pendingTimes, onTarget)
            } else {
                check(System.currentTimeMillis() - lastProgressAt < STALL_TIMEOUT_MILLISECONDS) {
                    "decoder stalled, ${pendingTimes.size} frames left"
                }
            }
        }
    }

    /** 출력 1장: 목표(그 시각 + 건너뛴 앞 목표)면 그려 읽고, 다음 목표 GOP 가 멀면 이동 */
    private fun handleOutput(outputIndex: Int, pendingTimes: java.util.SortedSet<Long>, onTarget: (List<Long>) -> Unit) {
        val presentationTime = bufferInfo.presentationTimeUs
        val isEndOfStream = bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
        val claimedTimes = if (bufferInfo.size > 0) pendingTimes.headSet(presentationTime + 1).toList() else emptyList()
        codec.releaseOutputBuffer(outputIndex, claimedTimes.isNotEmpty())
        if (bufferInfo.size > 0) lastOutputTime = presentationTime
        if (isEndOfStream) isOutputEnded = true
        if (claimedTimes.isEmpty()) return
        pendingTimes.removeAll(claimedTimes.toSet())
        onTarget(claimedTimes)
        val nextTarget = pendingTimes.firstOrNull() ?: return
        if (sampleIndex.syncBefore(nextTarget) - presentationTime > MINIMUM_SKIP_AHEAD_MICROSECONDS) seekTo(nextTarget)
    }

    /** 이동 필요 판정: 첫 호출, 끝까지 간 뒤, 이미 지난 프레임, 다음 GOP 가 2초 넘게 앞 */
    private fun shouldSeekBefore(targetTime: Long): Boolean =
        !hasPosition || isOutputEnded || targetTime <= lastOutputTime ||
            sampleIndex.syncBefore(targetTime) - lastOutputTime > MINIMUM_SKIP_AHEAD_MICROSECONDS

    /** 목표가 속한 GOP 시작 키프레임으로 이동 (디코더 비움) */
    private fun seekTo(targetTime: Long) {
        extractor.seekTo(targetTime, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
        codec.flush()
        isInputEnded = false
        isOutputEnded = false
        hasPosition = true
        lastOutputTime = sampleIndex.syncBefore(targetTime) - 1
    }

    /** 입력 1개 넣기 (빈 입력 칸이 없으면 false) */
    private fun feedOneInput(): Boolean {
        if (isInputEnded) return false
        val inputIndex = codec.dequeueInputBuffer(0L)
        if (inputIndex < 0) return false
        val inputBuffer = codec.getInputBuffer(inputIndex)!!
        val sampleSize = extractor.readSampleData(inputBuffer, 0)
        if (sampleSize < 0) {
            codec.queueInputBuffer(inputIndex, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
            isInputEnded = true
        } else {
            codec.queueInputBuffer(inputIndex, 0, sampleSize, extractor.sampleTime, 0)
            extractor.advance()
        }
        return true
    }

    /** 하드웨어 디코더 시작 (처리량 우선 힌트, 거부하면 힌트 없이 다시, 회전은 앱이 적용) */
    private fun createStartedCodec(): MediaCodec {
        val hintedFormat = trackFormatWithoutRotation().apply {
            // 실시간 재생 세션이 아니라 일괄 처리로 클럭을 잡게 함 (바쁜 기기에서 약 3배 차이)
            setInteger(MediaFormat.KEY_PRIORITY, 1)
            setInteger(MediaFormat.KEY_OPERATING_RATE, Short.MAX_VALUE.toInt())
        }
        val hintedCodec = MediaCodec.createDecoderByType(sampleIndex.mime)
        try {
            hintedCodec.configure(hintedFormat, renderer.surface, null, 0)
            hintedCodec.start()
            return hintedCodec
        } catch (_: Exception) {
            hintedCodec.release()
        }
        val plainCodec = MediaCodec.createDecoderByType(sampleIndex.mime)
        try {
            plainCodec.configure(trackFormatWithoutRotation(), renderer.surface, null, 0)
            plainCodec.start()
        } catch (error: Exception) {
            plainCodec.release()
            throw error
        }
        return plainCodec
    }

    private fun trackFormatWithoutRotation(): MediaFormat =
        extractor.getTrackFormat(sampleIndex.trackIndex).apply {
            if (sampleIndex.rotationDegrees != 0) setInteger(MediaFormat.KEY_ROTATION, 0)
        }

    /** 목표 크기 > 회전 전 그리기 크기 (contain, pro_video_editor 썸네일 경로와 같은 float 계산·버림) */
    private fun renderSizeOf(outputWidth: Int, outputHeight: Int): Pair<Int, Int> {
        val rotatedWidth = if (sampleIndex.isQuarterTurn) sampleIndex.storedHeight else sampleIndex.storedWidth
        val rotatedHeight = if (sampleIndex.isQuarterTurn) sampleIndex.storedWidth else sampleIndex.storedHeight
        val scale = minOf(outputWidth.toFloat() / rotatedWidth, outputHeight.toFloat() / rotatedHeight)
        val finalWidth = (rotatedWidth * scale).toInt().coerceAtLeast(1)
        val finalHeight = (rotatedHeight * scale).toInt().coerceAtLeast(1)
        return if (sampleIndex.isQuarterTurn) Pair(finalHeight, finalWidth) else Pair(finalWidth, finalHeight)
    }

    private fun isInside(region: PixelRect, width: Int, height: Int): Boolean =
        region.left >= 0 && region.top >= 0 && region.width > 0 && region.height > 0 &&
            region.left + region.width <= width && region.top + region.height <= height

    private companion object {
        const val DEQUEUE_TIMEOUT_MICROSECONDS = 10_000L
        // 출력이 이만큼 없으면 멈춘 디코더로 보고 실패 (앱이 썸네일 경로로 대체)
        const val STALL_TIMEOUT_MILLISECONDS = 10_000L
        // 다음 목표 GOP 가 이보다 멀면 디코드 대신 이동 (pro_video_editor 와 같은 값)
        const val MINIMUM_SKIP_AHEAD_MICROSECONDS = 2_000_000L
    }
}
