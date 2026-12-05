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

    /** 방금 렌더한 프레임 기다리기 > 지정 크기로 그리기 > RGBA(위 행부터, 회전 전) 읽기 (배열은 다음 호출에 재사용) */
    fun readFrame(width: Int, height: Int): ByteArray {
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
        GLES20.glReadPixels(0, 0, width, height, GLES20.GL_RGBA, GLES20.GL_UNSIGNED_BYTE, readBuffer)
        checkGlError("glReadPixels")
        readBuffer.rewind()
        readBuffer.get(rgbaPixels, 0, width * height * RGBA_BYTES_PER_PIXEL)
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
        const val FRAGMENT_SHADER = """
#extension GL_OES_EGL_image_external : require
precision mediump float;
varying vec2 vTextureCoord;
uniform samplerExternalOES sTexture;
void main() {
    gl_FragColor = texture2D(sTexture, vTextureCoord);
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
