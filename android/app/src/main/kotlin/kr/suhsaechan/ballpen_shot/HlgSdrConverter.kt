package kr.suhsaechan.ballpen_shot

import android.content.Context
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * 내보내기 전 HLG > 8bit SDR 변환: 톤 매핑 없이 SDR 로 읽어 편집 화면과 같은 색 (#531)
 * HLG 만 대상, PQ(HDR10)·SDR 은 그대로 두고 플러그인 처리에 맡김
 */
@OptIn(UnstableApi::class)
class HlgSdrConverter(private val context: Context) {
    // 진행 중인 변환 (취소용, 메인 스레드에서만 접근)
    private var transformer: Transformer? = null
    private var pendingResult: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "convert" -> convert(
                    call.argument<String>("sourcePath")!!,
                    call.argument<String>("outputPath")!!,
                    result,
                )
                "cancel" -> {
                    cancel()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** HLG 가 아니면 false, 변환해 outputPath 를 만들면 true, 기기가 거부하면 오류 */
    private fun convert(sourcePath: String, outputPath: String, result: MethodChannel.Result) {
        try {
            if (!isHlg(sourcePath)) {
                result.success(false)
                return
            }
            val encoderFactory = DefaultEncoderFactory.Builder(context)
                .setEnableFallback(true)
                .setRequestedVideoEncoderSettings(
                    VideoEncoderSettings.Builder().setBitrate(readBitrate(sourcePath)).build(),
                )
                .build()
            val started = Transformer.Builder(context)
                .setVideoMimeType(MimeTypes.VIDEO_H264)
                .setEncoderFactory(encoderFactory)
                .addListener(object : Transformer.Listener {
                    override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                        finish { it.success(true) }
                    }

                    override fun onError(
                        composition: Composition,
                        exportResult: ExportResult,
                        exportException: ExportException,
                    ) {
                        Log.w(TAG, "convert failed : ${exportException.errorCodeName}")
                        File(outputPath).delete()
                        finish { it.error("convert_failed", exportException.errorCodeName, null) }
                    }
                })
                .build()
            val item = EditedMediaItem.Builder(MediaItem.fromUri(android.net.Uri.fromFile(File(sourcePath)))).build()
            val composition = Composition.Builder(EditedMediaItemSequence.Builder(item).build())
                .setHdrMode(Composition.HDR_MODE_EXPERIMENTAL_FORCE_INTERPRET_HDR_AS_SDR)
                .build()
            pendingResult = result
            transformer = started
            started.start(composition, outputPath)
        } catch (error: Exception) {
            Log.w(TAG, "convert not started : ${error.javaClass.simpleName}")
            transformer = null
            pendingResult = null
            result.error("convert_failed", error.javaClass.simpleName, null)
        }
    }

    private fun cancel() {
        transformer?.cancel()
        finish { it.error("cancelled", null, null) }
    }

    private fun finish(reply: (MethodChannel.Result) -> Unit) {
        val result = pendingResult ?: return
        pendingResult = null
        transformer = null
        reply(result)
    }

    private fun isHlg(path: String): Boolean {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(path)
            return (0 until extractor.trackCount).map(extractor::getTrackFormat).any { format ->
                format.getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true &&
                    format.containsKey(MediaFormat.KEY_COLOR_TRANSFER) &&
                    format.getInteger(MediaFormat.KEY_COLOR_TRANSFER) == MediaFormat.COLOR_TRANSFER_HLG
            }
        } finally {
            extractor.release()
        }
    }

    // 원본 비트레이트 (플러그인이 다시 인코딩하므로 중간 파일에서 화질을 잃지 않게, 읽기 실패는 20Mbps)
    private fun readBitrate(path: String): Int {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(path)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_BITRATE)?.toIntOrNull()
                ?: DEFAULT_BITRATE
        } finally {
            retriever.release()
        }
    }

    private companion object {
        const val CHANNEL = "kr.suhsaechan.ballpen_shot/hlg_sdr"
        const val TAG = "HlgSdrConverter"
        const val DEFAULT_BITRATE = 20_000_000
    }
}
