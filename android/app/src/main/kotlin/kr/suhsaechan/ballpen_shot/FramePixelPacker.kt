package kr.suhsaechan.ballpen_shot

/** 화면 좌표 사각형 (회전 반영된 표시 화면 기준, 픽셀) */
data class PixelRect(val left: Int, val top: Int, val width: Int, val height: Int)

/** 넘길 화소 형식: gray 1바이트(앱 밝기 가중치), rgb 3바이트 */
enum class FramePixelFormat(val bytesPerPixel: Int) {
    GRAY(1),
    RGB(3);

    companion object {
        fun fromName(name: String): FramePixelFormat = when (name) {
            "gray" -> GRAY
            "rgb" -> RGB
            else -> throw IllegalArgumentException("unknown pixel format $name")
        }
    }
}

/**
 * 회전 전 RGBA(위 행부터) > 표시 방향으로 돌린 화면의 영역 > 회색 또는 RGB
 * 회전은 Bitmap postRotate(90·180·270)와 같은 화소 이동, 회색은 lib encoded_frame_decoder.dart 와 같은 가중치
 */
object FramePixelPacker {
    // 밝기 환산 가중치 (합 256, encoded_frame_decoder.dart 와 같은 값): 빨강, 초록, 파랑
    private const val RED_LUMA_WEIGHT = 77
    private const val GREEN_LUMA_WEIGHT = 150
    private const val BLUE_LUMA_WEIGHT = 29
    private const val RGBA_BYTES_PER_PIXEL = 4

    fun displayWidth(renderWidth: Int, renderHeight: Int, rotationDegrees: Int): Int =
        if (rotationDegrees % 180 == 0) renderWidth else renderHeight

    fun displayHeight(renderWidth: Int, renderHeight: Int, rotationDegrees: Int): Int =
        if (rotationDegrees % 180 == 0) renderHeight else renderWidth

    /** 표시 화면 영역 > 그 화소가 있는 회전 전 사각형 (영역은 표시 화면 안) */
    fun sourceRectOf(region: PixelRect, renderWidth: Int, renderHeight: Int, rotationDegrees: Int): PixelRect =
        when (rotationDegrees) {
            90 -> PixelRect(region.top, renderHeight - region.left - region.width, region.height, region.width)
            180 -> PixelRect(
                renderWidth - region.left - region.width,
                renderHeight - region.top - region.height,
                region.width,
                region.height,
            )
            270 -> PixelRect(renderWidth - region.top - region.height, region.left, region.height, region.width)
            else -> region
        }

    /** 잘라 읽은 RGBA 전체(회전 전) > 표시 방향 화소, C 를 못 쓰면 Kotlin 계산 */
    fun packAll(
        rgba: ByteArray,
        sourceWidth: Int,
        sourceHeight: Int,
        rotationDegrees: Int,
        format: FramePixelFormat,
    ): ByteArray {
        val output = ByteArray(sourceWidth * sourceHeight * format.bytesPerPixel)
        val isPacked = FramePackNative.isLoaded && FramePackNative.pack(
            rgba, sourceWidth, sourceHeight, rotationDegrees, output, format == FramePixelFormat.GRAY,
        )
        if (isPacked) return output
        val region = PixelRect(
            0,
            0,
            displayWidth(sourceWidth, sourceHeight, rotationDegrees),
            displayHeight(sourceWidth, sourceHeight, rotationDegrees),
        )
        return pack(rgba, sourceWidth, sourceHeight, rotationDegrees, region, format)
    }

    /** 영역(없으면 전체)을 표시 방향 화소로 (영역은 표시 화면 안이어야 함) */
    fun pack(
        rgba: ByteArray,
        renderWidth: Int,
        renderHeight: Int,
        rotationDegrees: Int,
        region: PixelRect,
        format: FramePixelFormat,
    ): ByteArray {
        val output = ByteArray(region.width * region.height * format.bytesPerPixel)
        // 표시 화면에서 오른쪽 한 칸 = 회전 전 화소 번호 증가량 (0: +1, 90: -너비, 180: -1, 270: +너비)
        val sourceStepPerColumn = when (rotationDegrees) {
            90 -> -renderWidth
            180 -> -1
            270 -> renderWidth
            else -> 1
        }
        var outputIndex = 0
        for (displayY in region.top until region.top + region.height) {
            var sourcePixel = toSourcePixel(region.left, displayY, renderWidth, renderHeight, rotationDegrees)
            repeat(region.width) {
                val sourceIndex = sourcePixel * RGBA_BYTES_PER_PIXEL
                val red = rgba[sourceIndex].toInt() and 0xFF
                val green = rgba[sourceIndex + 1].toInt() and 0xFF
                val blue = rgba[sourceIndex + 2].toInt() and 0xFF
                if (format == FramePixelFormat.GRAY) {
                    output[outputIndex++] =
                        ((RED_LUMA_WEIGHT * red + GREEN_LUMA_WEIGHT * green + BLUE_LUMA_WEIGHT * blue) shr 8)
                            .toByte()
                } else {
                    output[outputIndex++] = red.toByte()
                    output[outputIndex++] = green.toByte()
                    output[outputIndex++] = blue.toByte()
                }
                sourcePixel += sourceStepPerColumn
            }
        }
        return output
    }

    /** 표시 화면 (x, y) > 회전 전 화소 번호 (시계 방향 회전 각도 기준) */
    private fun toSourcePixel(displayX: Int, displayY: Int, renderWidth: Int, renderHeight: Int, rotationDegrees: Int): Int =
        when (rotationDegrees) {
            90 -> (renderHeight - 1 - displayX) * renderWidth + displayY
            180 -> (renderHeight - 1 - displayY) * renderWidth + (renderWidth - 1 - displayX)
            270 -> displayX * renderWidth + (renderWidth - 1 - displayY)
            else -> displayY * renderWidth + displayX
        }
}
