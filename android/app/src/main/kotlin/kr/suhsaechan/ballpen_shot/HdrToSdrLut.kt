package kr.suhsaechan.ballpen_shot

import android.media.MediaFormat
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.pow

/**
 * HDR(HLG·PQ) 부호값 > SDR(BT.709) 부호값 색 변환표 (GlFrameRenderer 셰이더와 같은 식)
 * 부호값 > 선형 빛 > BT.709 > 최대 채널 Hable 톤맵 > BT.709 OETF (ffmpeg zscale+hable 기준에 맞춤)
 */
object HdrToSdrLut {
    // 한 변 격자 수 (HLG 어두운 쪽 제곱근 구간까지 보간 오차가 몇 단계 안 되게)
    private const val GRID_SIZE = 65

    /** 격자 [빨강][초록][파랑] > 0xFFRRGGBB */
    fun createCube(colorTransfer: Int): Array<Array<IntArray>> {
        val isHlg = colorTransfer == MediaFormat.COLOR_TRANSFER_HLG
        return Array(GRID_SIZE) { redIndex ->
            Array(GRID_SIZE) { greenIndex ->
                IntArray(GRID_SIZE) { blueIndex ->
                    val signal = doubleArrayOf(
                        redIndex / (GRID_SIZE - 1.0),
                        greenIndex / (GRID_SIZE - 1.0),
                        blueIndex / (GRID_SIZE - 1.0),
                    )
                    val light = if (isHlg) hlgToDisplayLight(signal) else pqToDisplayLight(signal)
                    val sdr = toBt709Code(light, isHlg)
                    (0xFF shl 24) or (toByte(sdr[0]) shl 16) or (toByte(sdr[1]) shl 8) or toByte(sdr[2])
                }
            }
        }
    }

    private fun toByte(value: Double): Int = (value.coerceIn(0.0, 1.0) * 255.0 + 0.5).toInt()

    // HLG: 장면광 * 휘도^-0.22 * 1.18 (기준 영상 평균 밝기·채도에 맞춘 실측 계수)
    private fun hlgToDisplayLight(signal: DoubleArray): DoubleArray {
        val scene = DoubleArray(3) {
            val value = signal[it]
            if (value < 0.5) value * value / 3.0 else (exp((value - 0.55991073) / 0.17883277) + 0.28466892) / 12.0
        }
        val sceneLuma = 0.2627 * scene[0] + 0.678 * scene[1] + 0.0593 * scene[2]
        val gain = max(sceneLuma, 1e-6).pow(-0.22) * 1.18
        return DoubleArray(3) { scene[it] * gain }
    }

    // PQ: 1 = 100nit
    private fun pqToDisplayLight(signal: DoubleArray): DoubleArray = DoubleArray(3) {
        val root = signal[it].coerceIn(0.0, 1.0).pow(1.0 / 78.84375)
        val numerator = max(root - 0.8359375, 0.0)
        val denominator = 18.8515625 - 18.6875 * root
        (numerator / denominator).pow(1.0 / 0.1593017578125) * 100.0
    }

    private fun toBt709Code(light2020: DoubleArray, isHlg: Boolean): DoubleArray {
        var light = doubleArrayOf(
            max(1.6605 * light2020[0] - 0.5876 * light2020[1] - 0.0728 * light2020[2], 0.0),
            max(-0.1246 * light2020[0] + 1.1329 * light2020[1] - 0.0083 * light2020[2], 0.0),
            max(-0.0182 * light2020[0] - 0.1006 * light2020[1] + 1.1187 * light2020[2], 0.0),
        )
        if (!isHlg) {
            // PQ 만 채도 20% 줄임 (기준 영상 채도에 맞춤)
            val luma = 0.2126 * light[0] + 0.7152 * light[1] + 0.0722 * light[2]
            light = DoubleArray(3) { max(luma + 0.8 * (light[it] - luma), 0.0) }
        }
        val signal = max(light.max(), 1e-6)
        val scale = hable(signal) / hable(if (isHlg) 1.0 else 6.0) / signal
        return DoubleArray(3) { toBt709Oetf((light[it] * scale).coerceIn(0.0, 1.0)) }
    }

    private fun hable(x: Double): Double =
        (x * (x * 0.15 + 0.05) + 0.004) / (x * (x * 0.15 + 0.5) + 0.06) - 0.02 / 0.3

    private fun toBt709Oetf(light: Double): Double =
        if (light < 0.018) 4.5 * light else 1.099 * max(light, 1e-6).pow(0.45) - 0.099
}
