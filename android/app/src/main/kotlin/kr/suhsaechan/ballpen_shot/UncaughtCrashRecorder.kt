package kr.suhsaechan.ballpen_shot

import android.content.Context
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter

/**
 * JVM 미처리 예외 기록 (#281): 기본 핸들러 감싸기 > 스레드·예외·스택을 앱 내부 파일에 기록 > 기존 핸들러 이어 호출
 * 다음 실행 때 ProcessExitChannel 이 한 번 읽고 지움 (직전 종료 보고 crashTrace)
 */
object UncaughtCrashRecorder {
    // 기록 파일: {filesDir}/crash_report/last_jvm_crash.txt
    private const val DIRECTORY_NAME = "crash_report"
    private const val FILE_NAME = "last_jvm_crash.txt"
    // 기록 최대 길이 (16KB, Dart PreviousProcessExit.maximumCrashTraceLength 와 같음)
    const val MAXIMUM_TRACE_LENGTH = 16 * 1024

    private var isInstalled = false
    // 프로세스당 한 번 읽은 직전 기록 (채널이 여러 번 불려도 같은 값)
    private var consumedPreviousTrace: String? = null
    private var hasConsumedPreviousTrace = false

    /** 기본 핸들러 감싸기 (프로세스당 한 번, 기존 핸들러 체인 유지) */
    @Synchronized
    fun install(context: Context) {
        if (isInstalled) return
        isInstalled = true
        val crashFile = crashFileOf(context.applicationContext)
        val previousHandler = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            // 기록 실패해도 기존 처리(시스템 크래시·다른 수집기)는 반드시 이어감
            try {
                writeCrash(crashFile, thread, throwable)
            } catch (_: Throwable) {
            }
            previousHandler?.uncaughtException(thread, throwable)
        }
    }

    /** 직전 프로세스 기록 읽기 > 파일 삭제 (없으면 null, 프로세스당 한 번만 파일 접근) */
    @Synchronized
    fun consumePreviousTrace(context: Context): String? {
        if (hasConsumedPreviousTrace) return consumedPreviousTrace
        hasConsumedPreviousTrace = true
        consumedPreviousTrace = try {
            val crashFile = crashFileOf(context.applicationContext)
            if (!crashFile.exists()) {
                null
            } else {
                crashFile.readText().take(MAXIMUM_TRACE_LENGTH).also { crashFile.delete() }
            }
        } catch (_: Exception) {
            null
        }
        return consumedPreviousTrace
    }

    // 형식: 첫 줄 "jvmUncaught thread=<이름> at=<epoch ms>", 이어서 printStackTrace (원인 포함)
    private fun writeCrash(crashFile: File, thread: Thread, throwable: Throwable) {
        val stackWriter = StringWriter()
        throwable.printStackTrace(PrintWriter(stackWriter))
        val contents = "jvmUncaught thread=${thread.name} at=${System.currentTimeMillis()}\n$stackWriter"
        crashFile.parentFile?.mkdirs()
        crashFile.writeText(contents.take(MAXIMUM_TRACE_LENGTH))
    }

    private fun crashFileOf(context: Context): File =
        File(File(context.filesDir, DIRECTORY_NAME), FILE_NAME)
}
