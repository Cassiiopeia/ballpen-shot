package kr.suhsaechan.ballpen_shot

import android.graphics.SurfaceTexture
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.os.Handler
import android.os.HandlerThread
import android.os.Process
import android.view.Surface
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer

/**
 * 디코더 출력 > 외부 텍스처 > 지정 크기 pbuffer 그리기 > RGBA (셰이더·축소는 pro_video_editor 썸네일 경로와 같음)
 * 만든 스레드에서만 호출 (EGL 문맥이 그 스레드에 묶임)
 */
class GlFrameRenderer {
    private var eglDisplay: EGLDisplay = EGL14.EGL_NO_DISPLAY
    private var eglContext: EGLContext = EGL14.EGL_NO_CONTEXT
    private var eglSurface: EGLSurface = EGL14.EGL_NO_SURFACE
    private lateinit var eglConfig: EGLConfig
    private val textureId: Int
    private val program: Int
    private val surfaceTexture: SurfaceTexture
    private val listenerThread =
        HandlerThread("GlFrameRenderer", Process.THREAD_PRIORITY_DISPLAY).apply { start() }
    private val frameLock = Object()
    private var isFrameAvailable = false
    private val textureTransform = FloatArray(16)
    // 지금 pbuffer 크기 (요청 크기가 바뀌면 다시 만듦)
    private var renderWidth = 0
    private var renderHeight = 0
    private var readBuffer: ByteBuffer = ByteBuffer.allocateDirect(4)
    private var rgbaPixels = ByteArray(0)

    // 원본 색 전달 함수 (MediaFormat.COLOR_TRANSFER_*): HLG·PQ 면 셰이더가 SDR 로 톤 매핑, 그 외는 그대로
    var colorTransfer = android.media.MediaFormat.COLOR_TRANSFER_SDR_VIDEO

    val surface: Surface

    init {
        setupEgl()
        resizeSurface(1, 1)
        program = buildProgram()
        textureId = createExternalTexture()
        surfaceTexture = SurfaceTexture(textureId)
        surfaceTexture.setOnFrameAvailableListener(
            {
                synchronized(frameLock) {
                    isFrameAvailable = true
                    frameLock.notifyAll()
                }
            },
            Handler(listenerThread.looper),
        )
        surface = Surface(surfaceTexture)
    }

    /**
     * 방금 렌더한 프레임 기다리기 > 지정 크기로 그리기 > 그중 readRect 의 RGBA(위 행부터, 회전 전) 읽기
     * 배열은 다음 호출에 재사용: 앞 readRect.width x height x 4 바이트만 이번 값
     */
    fun readFrame(width: Int, height: Int, readRect: PixelRect): ByteArray {
        awaitFrame()
        if (width != renderWidth || height != renderHeight) resizeSurface(width, height)
        surfaceTexture.updateTexImage()
        surfaceTexture.getTransformMatrix(textureTransform)

        GLES20.glViewport(0, 0, width, height)
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT)
        GLES20.glUseProgram(program)
        val positionLocation = GLES20.glGetAttribLocation(program, "aPosition")
        val textureCoordinateLocation = GLES20.glGetAttribLocation(program, "aTextureCoord")
        val transformLocation = GLES20.glGetUniformLocation(program, "uSTMatrix")
        GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, textureId)
        GLES20.glUniformMatrix4fv(transformLocation, 1, false, textureTransform, 0)
        GLES20.glUniform1f(GLES20.glGetUniformLocation(program, "uTransfer"), hdrModeOf(colorTransfer))
        GLES20.glEnableVertexAttribArray(positionLocation)
        GLES20.glVertexAttribPointer(positionLocation, 2, GLES20.GL_FLOAT, false, 0, QUAD_POSITIONS)
        GLES20.glEnableVertexAttribArray(textureCoordinateLocation)
        GLES20.glVertexAttribPointer(
            textureCoordinateLocation, 2, GLES20.GL_FLOAT, false, 0, QUAD_TEXTURE_COORDINATES,
        )
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        GLES20.glDisableVertexAttribArray(positionLocation)
        GLES20.glDisableVertexAttribArray(textureCoordinateLocation)

        readBuffer.rewind()
        // 텍스처를 뒤집어 그려 GL 의 y 가 위 행부터의 행 번호와 같음
        GLES20.glReadPixels(
            readRect.left, readRect.top, readRect.width, readRect.height,
            GLES20.GL_RGBA, GLES20.GL_UNSIGNED_BYTE, readBuffer,
        )
        checkGlError("glReadPixels")
        readBuffer.rewind()
        readBuffer.get(rgbaPixels, 0, readRect.width * readRect.height * RGBA_BYTES_PER_PIXEL)
        return rgbaPixels
    }

    fun release() {
        surface.release()
        surfaceTexture.release()
        listenerThread.quitSafely()
        if (eglDisplay == EGL14.EGL_NO_DISPLAY) return
        EGL14.eglMakeCurrent(eglDisplay, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
        if (eglSurface != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(eglDisplay, eglSurface)
        if (eglContext != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(eglDisplay, eglContext)
        EGL14.eglReleaseThread()
        EGL14.eglTerminate(eglDisplay)
        eglDisplay = EGL14.EGL_NO_DISPLAY
    }

    private fun awaitFrame() {
        synchronized(frameLock) {
            val deadline = System.currentTimeMillis() + FRAME_WAIT_TIMEOUT_MILLISECONDS
            while (!isFrameAvailable) {
                val waitMilliseconds = deadline - System.currentTimeMillis()
                check(waitMilliseconds > 0) { "timed out waiting for decoder frame" }
                frameLock.wait(waitMilliseconds)
            }
            isFrameAvailable = false
        }
    }

    /** pbuffer 를 지정 크기로 다시 만들고 읽기 버퍼도 맞춤 */
    private fun resizeSurface(width: Int, height: Int) {
        if (eglSurface != EGL14.EGL_NO_SURFACE) {
            EGL14.eglMakeCurrent(eglDisplay, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
            EGL14.eglDestroySurface(eglDisplay, eglSurface)
        }
        eglSurface = EGL14.eglCreatePbufferSurface(
            eglDisplay, eglConfig,
            intArrayOf(EGL14.EGL_WIDTH, width, EGL14.EGL_HEIGHT, height, EGL14.EGL_NONE), 0,
        )
        check(eglSurface != EGL14.EGL_NO_SURFACE) { "unable to create pbuffer surface" }
        check(EGL14.eglMakeCurrent(eglDisplay, eglSurface, eglSurface, eglContext)) { "eglMakeCurrent failed" }
        renderWidth = width
        renderHeight = height
        val byteCount = width * height * RGBA_BYTES_PER_PIXEL
        readBuffer = ByteBuffer.allocateDirect(byteCount).order(ByteOrder.LITTLE_ENDIAN)
        if (rgbaPixels.size < byteCount) rgbaPixels = ByteArray(byteCount)
    }

    private fun setupEgl() {
        eglDisplay = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        check(eglDisplay != EGL14.EGL_NO_DISPLAY) { "no EGL display" }
        val version = IntArray(2)
        check(EGL14.eglInitialize(eglDisplay, version, 0, version, 1)) { "unable to initialize EGL" }
        val configAttributes = intArrayOf(
            EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8, EGL14.EGL_ALPHA_SIZE, 8,
            EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT,
            EGL14.EGL_SURFACE_TYPE, EGL14.EGL_PBUFFER_BIT,
            EGL14.EGL_NONE,
        )
        val configs = arrayOfNulls<EGLConfig>(1)
        val configCount = IntArray(1)
        check(
            EGL14.eglChooseConfig(eglDisplay, configAttributes, 0, configs, 0, 1, configCount, 0) &&
                configCount[0] > 0,
        ) { "no suitable EGL config" }
        eglConfig = configs[0]!!
        eglContext = EGL14.eglCreateContext(
            eglDisplay, eglConfig, EGL14.EGL_NO_CONTEXT,
            intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE), 0,
        )
        check(eglContext != EGL14.EGL_NO_CONTEXT) { "unable to create EGL context" }
    }

    private fun buildProgram(): Int {
        val vertexShader = compileShader(GLES20.GL_VERTEX_SHADER, VERTEX_SHADER)
        val fragmentShader = compileShader(GLES20.GL_FRAGMENT_SHADER, FRAGMENT_SHADER)
        val program = GLES20.glCreateProgram()
        GLES20.glAttachShader(program, vertexShader)
        GLES20.glAttachShader(program, fragmentShader)
        GLES20.glLinkProgram(program)
        val linkStatus = IntArray(1)
        GLES20.glGetProgramiv(program, GLES20.GL_LINK_STATUS, linkStatus, 0)
        check(linkStatus[0] == GLES20.GL_TRUE) { "program link failed: ${GLES20.glGetProgramInfoLog(program)}" }
        GLES20.glDeleteShader(vertexShader)
        GLES20.glDeleteShader(fragmentShader)
        return program
    }

    private fun compileShader(type: Int, source: String): Int {
        val shader = GLES20.glCreateShader(type)
        GLES20.glShaderSource(shader, source)
        GLES20.glCompileShader(shader)
        val compileStatus = IntArray(1)
        GLES20.glGetShaderiv(shader, GLES20.GL_COMPILE_STATUS, compileStatus, 0)
        check(compileStatus[0] == GLES20.GL_TRUE) { "shader compile failed: ${GLES20.glGetShaderInfoLog(shader)}" }
        return shader
    }

    private fun createExternalTexture(): Int {
        val textures = IntArray(1)
        GLES20.glGenTextures(1, textures, 0)
        val target = GLES11Ext.GL_TEXTURE_EXTERNAL_OES
        GLES20.glBindTexture(target, textures[0])
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(target, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        checkGlError("createExternalTexture")
        return textures[0]
    }

    private fun checkGlError(operation: String) {
        val error = GLES20.glGetError()
        check(error == GLES20.GL_NO_ERROR) { "$operation: glError 0x${error.toString(16)}" }
    }

    private companion object {
        const val RGBA_BYTES_PER_PIXEL = 4
        // 디코더가 렌더한 프레임 도착 대기 상한
        const val FRAME_WAIT_TIMEOUT_MILLISECONDS = 2_500L

        // 화면 전체 사각형, 텍스처 좌표는 위아래 뒤집어 GL 아래부터 읽기가 위 행부터 나오게 함
        val QUAD_POSITIONS: FloatBuffer = floatBufferOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f)
        val QUAD_TEXTURE_COORDINATES: FloatBuffer = floatBufferOf(0f, 1f, 1f, 1f, 0f, 0f, 1f, 0f)

        const val VERTEX_SHADER = """
uniform mat4 uSTMatrix;
attribute vec4 aPosition;
attribute vec4 aTextureCoord;
varying vec2 vTextureCoord;
void main() {
    gl_Position = aPosition;
    vTextureCoord = (uSTMatrix * aTextureCoord).xy;
}
"""
        // 셰이더 uTransfer: 0 SDR(그대로), 1 HLG, 2 PQ
        fun hdrModeOf(colorTransfer: Int): Float = when (colorTransfer) {
            android.media.MediaFormat.COLOR_TRANSFER_HLG -> 1f
            android.media.MediaFormat.COLOR_TRANSFER_ST2084 -> 2f
            else -> 0f
        }

        // HDR(BT.2020 HLG·PQ 부호값) > 선형 빛 > BT.709 > 최대 채널 Hable 톤맵 > BT.709 OETF (ffmpeg zscale+hable 기준에 맞춤, HdrToSdrLut 와 같은 식)
        const val FRAGMENT_SHADER = """
#extension GL_OES_EGL_image_external : require
#ifdef GL_FRAGMENT_PRECISION_HIGH
precision highp float;
#else
precision mediump float;
#endif
varying vec2 vTextureCoord;
uniform samplerExternalOES sTexture;
uniform float uTransfer;

// HLG: 장면광 * 휘도^-0.22 * 1.18 (기준 영상 평균 밝기·채도에 맞춘 실측 계수)
vec3 hlgToDisplayLight(vec3 signal) {
    vec3 low = signal * signal / 3.0;
    vec3 high = (exp((signal - 0.55991073) / 0.17883277) + 0.28466892) / 12.0;
    vec3 scene = mix(low, high, step(vec3(0.5), signal));
    float sceneLuma = dot(scene, vec3(0.2627, 0.678, 0.0593));
    return scene * pow(max(sceneLuma, 1e-6), -0.22) * 1.18;
}

// PQ: 1 = 100nit
vec3 pqToDisplayLight(vec3 signal) {
    vec3 root = pow(clamp(signal, 0.0, 1.0), vec3(1.0 / 78.84375));
    vec3 numerator = max(root - 0.8359375, 0.0);
    vec3 denominator = 18.8515625 - 18.6875 * root;
    return pow(numerator / denominator, vec3(1.0 / 0.1593017578125)) * 100.0;
}

float hable(float x) {
    return (x * (x * 0.15 + 0.05) + 0.004) / (x * (x * 0.15 + 0.5) + 0.06) - 0.02 / 0.3;
}

// 가장 센 채널로 배율을 정해 색 비율 유지, peak 에서 1
vec3 toneMapByMaxChannel(vec3 light, float peak) {
    float signal = max(max(light.r, light.g), max(light.b, 1e-6));
    return light * (hable(signal) / hable(peak) / signal);
}

vec3 toBt709Code(vec3 light) {
    vec3 clamped = clamp(light, 0.0, 1.0);
    vec3 low = clamped * 4.5;
    vec3 high = 1.099 * pow(max(clamped, vec3(1e-6)), vec3(0.45)) - 0.099;
    return mix(high, low, step(clamped, vec3(0.018)));
}

void main() {
    vec4 color = texture2D(sTexture, vTextureCoord);
    if (uTransfer > 0.5) {
        bool isHlg = uTransfer < 1.5;
        vec3 light = isHlg ? hlgToDisplayLight(color.rgb) : pqToDisplayLight(color.rgb);
        light = max(mat3(
            1.6605, -0.1246, -0.0182,
            -0.5876, 1.1329, -0.1006,
            -0.0728, -0.0083, 1.1187
        ) * light, 0.0);
        if (!isHlg) {
            // PQ 만 채도 20% 줄임 (기준 영상 채도에 맞춤)
            float luma = dot(light, vec3(0.2126, 0.7152, 0.0722));
            light = max(vec3(luma) + 0.8 * (light - vec3(luma)), 0.0);
        }
        color.rgb = toBt709Code(toneMapByMaxChannel(light, isHlg ? 1.0 : 6.0));
    }
    gl_FragColor = color;
}
"""

        fun floatBufferOf(vararg values: Float): FloatBuffer =
            ByteBuffer.allocateDirect(values.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
                .apply {
                    put(values)
                    rewind()
                }
    }
}
