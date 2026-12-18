package kr.suhsaechan.ballpen_shot

import android.media.MediaFormat
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow

/**
 * HDR(HLG·PQ) 부호값 > SDR(BT.709) 부호값 색 변환표 (GlFrameRenderer 셰이더와 같은 식)
 * 부호값 > 선형 빛(SDR 흰색 203nit = 1) > BT.2020 > BT.709 > 0.75 위 부드럽게 눌러 > 감마 2.4
 */
object HdrToSdrLut {
    // 한 변 격자 수 (HLG 어두운 쪽 제곱근 구간까지 보간 오차가 몇 단계 안 되게)
    private const val GRID_SIZE = 49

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
                    val sdr = toBt709Code(light)
                    (0xFF shl 24) or (toByte(sdr[0]) shl 16) or (toByte(sdr[1]) shl 8) or toByte(sdr[2])
                }
            }
        }
    }

    private fun toByte(value: Double): Int = (value.coerceIn(0.0, 1.0) * 255.0 + 0.5).toInt()

    private fun hlgToDisplayLight(signal: DoubleArray): DoubleArray {
        val scene = DoubleArray(3) {
            val value = signal[it]
            if (value < 0.5) value * value / 3.0 else (exp((value - 0.55991073) / 0.17883277) + 0.28466892) / 12.0
        }
        // 시스템 감마 1.2 (1000nit 기준 OOTF), 1 = 1000nit
        val sceneLuma = 0.2627 * scene[0] + 0.678 * scene[1] + 0.0593 * scene[2]
        val gain = max(sceneLuma, 1e-6).pow(0.2) * (1000.0 / 203.0)
        return DoubleArray(3) { scene[it] * gain }
    }

    private fun pqToDisplayLight(signal: DoubleArray): DoubleArray = DoubleArray(3) {
        val root = signal[it].coerceIn(0.0, 1.0).pow(1.0 / 78.84375)
        val numerator = max(root - 0.8359375, 0.0)
        val denominator = 18.8515625 - 18.6875 * root
        (numerator / denominator).pow(1.0 / 0.1593017578125) * (10000.0 / 203.0)
    }

    private fun toBt709Code(light2020: DoubleArray): DoubleArray {
        val red = 1.6605 * light2020[0] - 0.5876 * light2020[1] - 0.0728 * light2020[2]
        val green = -0.1246 * light2020[0] + 1.1329 * light2020[1] - 0.0083 * light2020[2]
        val blue = -0.0182 * light2020[0] - 0.1006 * light2020[1] + 1.1187 * light2020[2]
        return doubleArrayOf(red, green, blue).map { softKnee(max(it, 0.0)).coerceIn(0.0, 1.0).pow(1.0 / 2.4) }
            .toDoubleArray()
    }

    // 0.75 까지는 그대로, 그 위는 1 로 부드럽게 수렴
    private fun softKnee(light: Double): Double =
        min(light, 0.75) + 0.25 * (1.0 - exp(-max(light - 0.75, 0.0) / 0.25))
}
