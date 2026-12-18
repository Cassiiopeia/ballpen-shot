package kr.suhsaechan.ballpen_shot

import android.media.MediaExtractor
import android.media.MediaFormat
import java.util.TreeSet

/**
 * 영상 트랙 표본 목록 (디코드 없이 1회 훑기): 표본·키프레임 시각, 디코더 설정값, 회전
 * 프레임 고르기는 pro_video_editor 썸네일 경로와 같은 규칙 (요청 시각에 가장 가까운 표본, 같으면 앞 표본)
 */
class VideoSampleIndex private constructor(
    val trackIndex: Int,
    val mime: String,
    // 저장 크기 (회전 전, 예: 1920x1080)
    val storedWidth: Int,
    val storedHeight: Int,
    // 표시 회전 (0, 90, 180, 270)
    val rotationDegrees: Int,
    // 색 전달 함수 (MediaFormat.COLOR_TRANSFER_*: 3 SDR, 6 PQ, 7 HLG, 없으면 SDR)
    val colorTransfer: Int,
    private val samplePresentationTimes: LongArray,
    private val syncPresentationTimes: TreeSet<Long>,
) {
    val isQuarterTurn: Boolean get() = rotationDegrees % 180 != 0

    /** 요청 시각 > 가장 가까운 표본 시각 (같은 거리면 앞 표본) */
    fun closestPresentationTime(timeMicroseconds: Long): Long {
        var position = java.util.Arrays.binarySearch(samplePresentationTimes, timeMicroseconds)
        if (position >= 0) return samplePresentationTimes[position]
        position = -position - 1
        val after = samplePresentationTimes.getOrNull(position)
        val before = samplePresentationTimes.getOrNull(position - 1)
        return when {
            before == null -> after!!
            after == null -> before
            after - timeMicroseconds < timeMicroseconds - before -> after
            else -> before
        }
    }

    /** 표본 시각이 속한 GOP 의 시작 키프레임 시각 */
    fun syncBefore(presentationTime: Long): Long =
        syncPresentationTimes.floor(presentationTime) ?: samplePresentationTimes.first()

    companion object {
        /** 첫 영상 트랙 훑기 (표본이 없으면 실패) */
        fun scan(videoPath: String): VideoSampleIndex {
            val extractor = MediaExtractor()
            try {
                extractor.setDataSource(videoPath)
                val trackIndex = (0 until extractor.trackCount).first {
                    extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)
                        ?.startsWith("video/") == true
                }
                extractor.selectTrack(trackIndex)
                val format = extractor.getTrackFormat(trackIndex)
                val sampleTimes = ArrayList<Long>(4096)
                val syncTimes = TreeSet<Long>()
                while (true) {
                    val sampleTime = extractor.sampleTime
                    if (sampleTime >= 0) {
                        sampleTimes.add(sampleTime)
                        if (extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC != 0) {
                            syncTimes.add(sampleTime)
                        }
                    }
                    if (!extractor.advance()) break
                }
                check(sampleTimes.isNotEmpty()) { "no video samples" }
                sampleTimes.sort()
                return VideoSampleIndex(
                    trackIndex = trackIndex,
                    mime = format.getString(MediaFormat.KEY_MIME)!!,
                    storedWidth = format.getInteger(MediaFormat.KEY_WIDTH),
                    storedHeight = format.getInteger(MediaFormat.KEY_HEIGHT),
                    rotationDegrees = if (format.containsKey(MediaFormat.KEY_ROTATION)) {
                        format.getInteger(MediaFormat.KEY_ROTATION)
                    } else {
                        0
                    },
                    colorTransfer = if (format.containsKey(MediaFormat.KEY_COLOR_TRANSFER)) {
                        format.getInteger(MediaFormat.KEY_COLOR_TRANSFER)
                    } else {
                        MediaFormat.COLOR_TRANSFER_SDR_VIDEO
                    },
                    samplePresentationTimes = sampleTimes.toLongArray(),
                    syncPresentationTimes = syncTimes,
                )
            } finally {
                extractor.release()
            }
        }

        private fun LongArray.getOrNull(position: Int): Long? =
            if (position in indices) this[position] else null
    }
}
