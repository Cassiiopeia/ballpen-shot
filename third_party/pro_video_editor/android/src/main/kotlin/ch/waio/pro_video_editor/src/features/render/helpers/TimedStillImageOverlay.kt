package ch.waio.pro_video_editor.src.features.render.helpers

import android.graphics.Bitmap
import androidx.media3.common.OverlaySettings
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.StaticOverlaySettings

/**
 * ballpen-shot (#372): 시간이 겹치지 않는 정지 층 여러 개를 그리는 overlay 1개
 * 지금 시각의 층만 디코드해 보관, 층이 바뀌면 이전 비트맵 해제 (층 수와 무관한 메모리)
 */
@UnstableApi
internal class TimedStillImageOverlay(
    private val layers: List<VideoSequenceBuilder.ImageLayerConfig>,
    private val decode: (VideoSequenceBuilder.ImageLayerConfig) -> PreparedOverlay?,
) : BitmapOverlay() {
    // 보이는 층이 없는 시각에 올리는 투명 1픽셀
    private val emptyBitmap = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)
    private val emptySettings = StaticOverlaySettings.Builder().build()
    private var shownIndex = -1
    private var shown: PreparedOverlay? = null

    // OverlayShaderProgram 은 texture id(getBitmap) 다음에 settings 를 읽음
    override fun getBitmap(presentationTimeUs: Long): Bitmap {
        show(layers.indexOfLast { it.isVisibleAt(presentationTimeUs) })
        return shown?.bitmap ?: emptyBitmap
    }

    override fun getOverlaySettings(presentationTimeUs: Long): OverlaySettings =
        shown?.overlaySettings ?: emptySettings

    override fun release() {
        super.release()
        show(-1)
    }

    private fun show(index: Int) {
        if (index == shownIndex) return
        shown?.bitmap?.recycle()
        shownIndex = index
        shown = if (index < 0) null else decode(layers[index])
    }

    // 양 끝 포함 (TimestampWrapper 와 같은 판정)
    private fun VideoSequenceBuilder.ImageLayerConfig.isVisibleAt(timeUs: Long): Boolean =
        (startUs == -1L || timeUs >= startUs) && (endUs == -1L || timeUs <= endUs)
}
