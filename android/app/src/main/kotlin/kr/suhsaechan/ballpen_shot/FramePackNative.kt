package kr.suhsaechan.ballpen_shot

/** native/frame_pack.c 호출 (hook/build.dart 가 빌드), 라이브러리가 없으면 isLoaded false */
object FramePackNative {
    val isLoaded: Boolean = try {
        System.loadLibrary("frame_pack")
        true
    } catch (_: UnsatisfiedLinkError) {
        false
    }

    /** 회전 전 RGBA 전체 > 표시 방향 회색·RGB, 배열 길이가 모자라면 false */
    external fun pack(
        rgba: ByteArray,
        sourceWidth: Int,
        sourceHeight: Int,
        rotationDegrees: Int,
        output: ByteArray,
        isGray: Boolean,
    ): Boolean
}
