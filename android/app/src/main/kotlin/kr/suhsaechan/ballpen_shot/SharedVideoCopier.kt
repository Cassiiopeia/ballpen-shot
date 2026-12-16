package kr.suhsaechan.ballpen_shot

import android.content.ContentResolver
import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import android.util.Log
import android.webkit.MimeTypeMap
import java.io.File
import java.io.IOException

/** 복사 결과: 앱 캐시 경로(받은 순서), 영상이 아니라 거절한 수, 읽기·쓰기 실패 수 */
class SharedVideoCopyResult(val videoPaths: List<String>, val rejectedCount: Int, val failedCount: Int)

/**
 * 공유받은 영상 복사 (#332): 오래된 사본 정리 > 영상 판정 > 앱 캐시로 복사
 * 공유 주소의 읽기 허락은 화면이 끝나면 사라져 바로 복사 (저장 공간 권한 없이 동작)
 */
class SharedVideoCopier(private val context: Context) {
    private val contentResolver: ContentResolver = context.contentResolver

    private class SourceInfo(val uri: Uri, val fileName: String, val sizeBytes: Long?)

    fun copy(videoUris: List<Uri>, onProgress: (Int) -> Unit): SharedVideoCopyResult {
        val sharedRoot = File(context.cacheDir, DIRECTORY_NAME)
        deleteExpiredCopies(sharedRoot)
        var rejectedCount = 0
        var failedCount = 0
        val sources = mutableListOf<SourceInfo>()
        for (uri in videoUris) {
            // 다른 앱이 준 content 주소만 (file 주소·우리 앱 내부 파일 지정 차단)
            if (uri.scheme != ContentResolver.SCHEME_CONTENT ||
                uri.authority.orEmpty().startsWith(context.packageName)
            ) {
                rejectedCount++
                continue
            }
            try {
                val source = readSourceInfo(uri)
                if (source == null) rejectedCount++ else sources.add(source)
            } catch (error: RuntimeException) {
                // 읽기 허락 없음, 지워진 항목 등
                logFailure(error)
                failedCount++
            }
        }
        // 크기를 하나라도 모르면 진행률 없이 표시
        val totalBytes = if (sources.all { it.sizeBytes != null }) sources.sumOf { it.sizeBytes!! } else 0L
        var copiedBytes = 0L
        var lastPercent = -1
        // 사본 폴더 이름의 앞부분 (묶음마다 다름)
        val batchStartedAt = System.currentTimeMillis()
        val videoPaths = copyEachSource(
            sources,
            copyOne = { position, source ->
                val target = File(File(sharedRoot, "${batchStartedAt}_$position"), source.fileName)
                copyFile(source.uri, target) { chunkBytes ->
                    copiedBytes += chunkBytes
                    if (totalBytes <= 0) return@copyFile
                    val percent = (copiedBytes * 100 / totalBytes).coerceIn(0, 100).toInt()
                    if (percent != lastPercent) {
                        lastPercent = percent
                        onProgress(percent)
                    }
                }
                target.absolutePath
            },
            // 저장 공간 부족, 클라우드 영상 내려받기 실패, 메모리 부족 등: 반쯤 쓴 파일 삭제
            onFailure = { position, _, error ->
                logFailure(error)
                File(sharedRoot, "${batchStartedAt}_$position").deleteRecursively()
                failedCount++
            },
        )
        return SharedVideoCopyResult(videoPaths, rejectedCount, failedCount)
    }

    /** 이름·크기 읽기, 영상이 아니면 null (형식 > 확장자 순으로 판정) */
    private fun readSourceInfo(uri: Uri): SourceInfo? {
        var displayName: String? = null
        var sizeBytes: Long? = null
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)
            ?.use { cursor ->
                if (!cursor.moveToFirst()) return@use
                val nameColumn = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                val sizeColumn = cursor.getColumnIndex(OpenableColumns.SIZE)
                if (nameColumn >= 0) displayName = cursor.getString(nameColumn)
                if (sizeColumn >= 0 && !cursor.isNull(sizeColumn)) sizeBytes = cursor.getLong(sizeColumn)
            }
        // 보낸 앱이 정한 이름: 폴더 부분 제거
        val baseName = displayName.orEmpty().substringAfterLast('/').substringAfterLast('\\')
        val extension = baseName.substringAfterLast('.', "").lowercase()
        val declaredType = contentResolver.getType(uri)
        val mimeType = if (declaredType == null || declaredType == UNKNOWN_MIME_TYPE) {
            MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension)
        } else {
            declaredType
        }
        if (mimeType?.startsWith(VIDEO_MIME_PREFIX) != true) return null
        // 보관함이 확장자로 사본 이름을 만들어 없으면 형식에서 채움
        val fileName = if (extension.isNotEmpty()) {
            baseName.takeLast(MAXIMUM_FILE_NAME_LENGTH)
        } else {
            val typeExtension = MimeTypeMap.getSingleton().getExtensionFromMimeType(mimeType) ?: DEFAULT_EXTENSION
            "$DEFAULT_BASE_NAME.$typeExtension"
        }
        return SourceInfo(uri, fileName, sizeBytes?.takeIf { it > 0 })
    }

    private fun copyFile(uri: Uri, target: File, onChunkCopied: (Int) -> Unit) {
        target.parentFile?.mkdirs()
        val input = contentResolver.openInputStream(uri) ?: throw IOException("no input stream")
        input.use { source ->
            target.outputStream().use { sink ->
                val buffer = ByteArray(BUFFER_BYTES)
                while (true) {
                    val readBytes = source.read(buffer)
                    if (readBytes < 0) break
                    sink.write(buffer, 0, readBytes)
                    onChunkCopied(readBytes)
                }
            }
        }
    }

    // 보관함은 자기 사본을 만들어 쓰므로 하루 지난 받은 사본은 삭제
    private fun deleteExpiredCopies(sharedRoot: File) {
        val expiredBefore = System.currentTimeMillis() - COPY_LIFETIME_MILLISECONDS
        sharedRoot.listFiles()?.filter { it.lastModified() < expiredBefore }?.forEach { it.deleteRecursively() }
    }

    private fun logFailure(error: Throwable) {
        Log.w(LOG_TAG, "[shared video] source failed : ${error.javaClass.simpleName}")
    }

    private companion object {
        const val LOG_TAG = "BallpenShot"
        const val DIRECTORY_NAME = "shared_videos"
        const val VIDEO_MIME_PREFIX = "video/"
        const val UNKNOWN_MIME_TYPE = "application/octet-stream"
        const val DEFAULT_BASE_NAME = "shared_video"
        const val DEFAULT_EXTENSION = "mp4"
        const val MAXIMUM_FILE_NAME_LENGTH = 80
        const val BUFFER_BYTES = 256 * 1024
        const val COPY_LIFETIME_MILLISECONDS = 24L * 60 * 60 * 1000
    }
}
