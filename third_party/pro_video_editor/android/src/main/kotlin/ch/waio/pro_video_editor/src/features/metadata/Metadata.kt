package ch.waio.pro_video_editor.src.features.metadata

import android.content.Context
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import ch.waio.pro_video_editor.src.features.metadata.models.MetadataConfig
import ch.waio.pro_video_editor.src.features.render.helpers.MediaInfoExtractor
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import java.io.File

/**
 * Service for extracting metadata from video files.
 *
 * This class provides functionality to retrieve comprehensive metadata information
 * from video files, including technical properties (dimensions, duration, bitrate)
 * and descriptive metadata (title, artist, album).
 */
class Metadata(private val context: Context) {

    // Create a dedicated coroutine scope for this service
    // SupervisorJob ensures that failures don't cancel sibling coroutines
    private val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())

    /**
     * Asynchronously retrieves metadata from a video file.
     *
     * This method runs on a background thread and extracts all available metadata
     * from the video file specified in the configuration. The operation is non-blocking
     * and results are delivered via callbacks.
     *
     * @param config Configuration containing the video file path and extraction parameters
     * @param onComplete Callback invoked with extracted metadata map on success
     * @param onError Callback invoked with exception if extraction fails
     */
    fun getMetadata(
        config: MetadataConfig,
        onComplete: (Map<String, Any>) -> Unit,
        onError: (Exception) -> Unit
    ) {
        scope.launch {
            try {
                val result = processVideo(config)
                onComplete(result)
            } catch (e: Exception) {
                onError(e)
            }
        }
    }

    /**
     * Asynchronously checks if a video file has an audio track.
     *
     * This method runs on a background thread and quickly inspects the video
     * to determine if it contains at least one audio track. This is useful to
     * check before attempting audio extraction operations.
     *
     * @param config Configuration containing the video file path
     * @param onComplete Callback invoked with result: true if audio track exists, false otherwise
     * @param onError Callback invoked with exception if check fails
     */
    fun hasAudioTrack(
        config: MetadataConfig,
        onComplete: (Boolean) -> Unit,
        onError: (Exception) -> Unit
    ) {
        scope.launch {
            try {
                val result = checkAudioTrack(config)
                onComplete(result)
            } catch (e: Exception) {
                onError(e)
            }
        }
    }

    /**
     * Internal method that performs the actual metadata extraction.
     *
     * Uses Android's MediaMetadataRetriever to extract both numeric and text-based
     * metadata from the video file. The extraction process is organized into categories:
     * - File properties (file size)
     * - Numeric metadata (duration, dimensions, rotation, bitrate)
     * - Text metadata (title, artist, author, album information)
     *
     * @param config Configuration containing the video file path
     * @return Map containing all extracted metadata with string keys and typed values
     * @throws Exception if the file cannot be accessed or metadata extraction fails
     */
    private fun processVideo(config: MetadataConfig): Map<String, Any> {
        val tempFile = File(config.inputPath)
        val retriever = MediaMetadataRetriever()

        try {
            retriever.setDataSource(tempFile.absolutePath)

            // Initialize metadata map with file size
            val metadata = mutableMapOf<String, Any>(
                "fileSize" to tempFile.length()
            )

            // Extract duration and bitrate
            // ballpen-shot (#1133): 화면 트랙 길이 우선 (컨테이너 길이는 더 긴 소리를 포함)
            val pictureUs = MediaInfoExtractor.getVideoDuration(tempFile.absolutePath)
            metadata["duration"] = if (pictureUs > 0) pictureUs / 1000.0 else
                retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                    ?.toDoubleOrNull() ?: 0.0
            metadata["bitrate"] =
                retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_BITRATE)
                    ?.toIntOrNull() ?: 0

            // Extract rotation
            val rotation =
                retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)
                    ?.toIntOrNull() ?: 0
            metadata["rotation"] = rotation

            // Extract raw dimensions
            val rawWidth =
                retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
                    ?.toIntOrNull() ?: 0
            val rawHeight =
                retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
                    ?.toIntOrNull() ?: 0

            // Apply rotation to get display dimensions (consistent with iOS/macOS)
            // For 90° or 270° rotation, swap width and height
            val isRotated90Or270 = rotation == 90 || rotation == 270
            if (isRotated90Or270) {
                metadata["width"] = rawHeight
                metadata["height"] = rawWidth
            } else {
                metadata["width"] = rawWidth
                metadata["height"] = rawHeight
            }

            // Extract audio track duration if audio track exists
            val hasAudio = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO)
            if (hasAudio == "yes") {
                // Extract actual audio track duration using MediaExtractor
                val audioDuration = extractAudioDuration(tempFile.absolutePath)
                if (audioDuration != null) {
                    metadata["audioDuration"] = audioDuration
                }
            }

            // Define text metadata keys mapping
            // These values are returned as-is (String)
            val textMetadata = mapOf(
                "title" to MediaMetadataRetriever.METADATA_KEY_TITLE,
                "artist" to MediaMetadataRetriever.METADATA_KEY_ARTIST,
                "author" to MediaMetadataRetriever.METADATA_KEY_AUTHOR,
                "album" to MediaMetadataRetriever.METADATA_KEY_ALBUM,
                "albumArtist" to MediaMetadataRetriever.METADATA_KEY_ALBUMARTIST,
                "date" to MediaMetadataRetriever.METADATA_KEY_DATE
            )

            // Extract text metadata, default to empty string if not present
            textMetadata.forEach { (key, metadataKey) ->
                metadata[key] = retriever.extractMetadata(metadataKey) ?: ""
            }

            // Extract GPS location (format: "+47.3769+008.5417/")
            val locationString =
                retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_LOCATION)
            if (locationString != null) {
                val (latitude, longitude) = parseLocationString(locationString)
                if (latitude != null) {
                    metadata["latitude"] = latitude
                }
                if (longitude != null) {
                    metadata["longitude"] = longitude
                }
            }

            // Extract frame rate (capture framerate, available from API 23+)
            val captureFrameRate =
                retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_CAPTURE_FRAMERATE)
            if (captureFrameRate != null) {
                val frameRate = captureFrameRate.toDoubleOrNull()
                if (frameRate != null && frameRate > 0) {
                    metadata["frameRate"] = frameRate
                }
            }
            // ballpen-shot (#532): 촬영 프레임률 태그는 일반 영상에 없음 > 트랙 프레임률
            if ("frameRate" !in metadata) {
                val frameRate = extractTrackFrameRate(tempFile.absolutePath)
                    ?: countedFrameRate(retriever)
                android.util.Log.i("ProVideoEditor", "frame rate fallback : $frameRate")
                frameRate?.let { metadata["frameRate"] = it }
            }

            // Camera make and model are not directly available in MediaMetadataRetriever
            // They would need to be extracted from EXIF data, which is typically for images.
            // For videos, these are often stored in proprietary formats.
            // We set empty strings to maintain API consistency across platforms.
            metadata["cameraMake"] = ""
            metadata["cameraModel"] = ""

            // Check if video is optimized for streaming (moov before mdat)
            // Only perform this check if explicitly requested (performance optimization)
            if (config.checkStreamingOptimization) {
                val isOptimizedForStreaming = checkStreamingOptimization(tempFile)
                if (isOptimizedForStreaming != null) {
                    metadata["isOptimizedForStreaming"] = isOptimizedForStreaming
                }
            }

            return metadata
        } finally {
            // Always release the retriever to free native resources
            retriever.release()
        }
    }

    /**
     * Internal method that checks if a video file has an audio track.
     *
     * Uses Android's MediaMetadataRetriever to check if the video contains
     * at least one audio track by inspecting the "has-audio" metadata key.
     *
     * @param config Configuration containing the video file path
     * @return true if the video has an audio track, false otherwise
     * @throws Exception if the file cannot be accessed or check fails
     */
    private fun checkAudioTrack(config: MetadataConfig): Boolean {
        val tempFile = File(config.inputPath)
        val retriever = MediaMetadataRetriever()

        try {
            retriever.setDataSource(tempFile.absolutePath)

            // Check if video has audio track
            val hasAudio = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO)
            return hasAudio == "yes"
        } finally {
            // Always release the retriever to free native resources
            retriever.release()
        }
    }

    /**
     * Parses a GPS location string into latitude and longitude coordinates.
     *
     * The location string format from video metadata is typically:
     * "+47.3769+008.5417/" (ISO 6709 format) or similar variations.
     *
     * @param locationString The raw location string from video metadata
     * @return A Pair containing the parsed latitude and longitude, or null values if parsing fails
     */
    private fun parseLocationString(locationString: String): Pair<Double?, Double?> {
        // Remove trailing slash and whitespace
        val cleaned = locationString.trim().trimEnd('/')

        // Pattern: +/-DD.DDDD+/-DDD.DDDD (ISO 6709 format)
        // First coordinate is latitude, second is longitude
        val signPositions = mutableListOf<Int>()
        for ((index, char) in cleaned.withIndex()) {
            if (char == '+' || char == '-') {
                signPositions.add(index)
            }
        }

        if (signPositions.size >= 2) {
            val latString = cleaned.substring(signPositions[0], signPositions[1])
            val lonString = cleaned.substring(signPositions[1])

            val latitude = latString.toDoubleOrNull()
            val longitude = lonString.toDoubleOrNull()

            return Pair(latitude, longitude)
        }

        return Pair(null, null)
    }

    /** ballpen-shot (#532): 프레임 수 / 길이 (Android 9 이상, 읽지 못하면 null) */
    private fun countedFrameRate(retriever: MediaMetadataRetriever): Double? {
        if (android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.P) return null
        val frameCount = retriever
            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_FRAME_COUNT)?.toDoubleOrNull()
        val durationMs = retriever
            .extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toDoubleOrNull()
        if (frameCount == null || durationMs == null || durationMs <= 0) return null
        return (frameCount * 1000 / durationMs).takeIf { it > 0 }
    }

    /** ballpen-shot (#532): 영상 트랙의 초당 프레임 수 (읽지 못하면 null) */
    private fun extractTrackFrameRate(filePath: String): Double? {
        val extractor = MediaExtractor()
        return try {
            extractor.setDataSource(filePath)
            (0 until extractor.trackCount)
                .map(extractor::getTrackFormat)
                .firstOrNull { it.getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true }
                ?.takeIf { it.containsKey(MediaFormat.KEY_FRAME_RATE) }
                ?.let { format ->
                    runCatching { format.getInteger(MediaFormat.KEY_FRAME_RATE).toDouble() }
                        .getOrElse { format.getFloat(MediaFormat.KEY_FRAME_RATE).toDouble() }
                }
                ?.takeIf { it > 0 }
        } catch (error: Exception) {
            null
        } finally {
            extractor.release()
        }
    }

    /**
     * Extracts the actual audio track duration using MediaExtractor.
     *
     * This method provides more accurate audio duration compared to the overall
     * video duration, especially when the audio track is shorter than the video.
     *
     * @param filePath Absolute path to the video file
     * @return Audio duration in milliseconds, or null if no audio track is found
     */
    private fun extractAudioDuration(filePath: String): Double? {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(filePath)

            // Find the audio track
            for (i in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: continue

                if (mime.startsWith("audio/")) {
                    // Extract duration from audio track format
                    if (format.containsKey(MediaFormat.KEY_DURATION)) {
                        val durationUs = format.getLong(MediaFormat.KEY_DURATION)
                        // Convert microseconds to milliseconds
                        return durationUs / 1000.0
                    }
                }
            }

            return null
        } catch (e: Exception) {
            return null
        } finally {
            extractor.release()
        }
    }

    /**
     * Checks if the video file is optimized for progressive streaming.
     *
     * For MP4/MOV files, this checks if the moov atom appears before the mdat atom.
     * When moov comes first, browsers can start playback before downloading the
     * entire file (progressive streaming / fast start).
     *
     * @param file The video file to check
     * @return true if optimized for streaming (moov before mdat), false if not,
     *         null if the format doesn't support this check or an error occurred
     */
    private fun checkStreamingOptimization(file: File): Boolean? {
        // Only check MP4/MOV/M4V files
        val extension = file.extension.lowercase()
        if (extension !in listOf("mp4", "mov", "m4v", "m4a")) {
            return null
        }

        try {
            file.inputStream().use { inputStream ->
                val buffer = ByteArray(8)
                var moovPosition: Long = -1
                var mdatPosition: Long = -1
                var position: Long = 0

                while (true) {
                    // Read atom header (4 bytes size + 4 bytes type)
                    val bytesRead = inputStream.read(buffer, 0, 8)
                    if (bytesRead < 8) break

                    // Parse atom size (big-endian)
                    val atomSize = ((buffer[0].toLong() and 0xFF) shl 24) or
                            ((buffer[1].toLong() and 0xFF) shl 16) or
                            ((buffer[2].toLong() and 0xFF) shl 8) or
                            (buffer[3].toLong() and 0xFF)

                    // Parse atom type
                    val atomType = String(buffer, 4, 4, Charsets.US_ASCII)

                    // Track positions of moov and mdat atoms
                    when (atomType) {
                        "moov" -> moovPosition = position
                        "mdat" -> mdatPosition = position
                    }

                    // If we found both, we can determine the result
                    if (moovPosition >= 0 && mdatPosition >= 0) {
                        return moovPosition < mdatPosition
                    }

                    // Handle extended size (atomSize == 1 means 64-bit size follows)
                    val actualSize = if (atomSize == 1L) {
                        // Read 64-bit size
                        val extBuffer = ByteArray(8)
                        if (inputStream.read(extBuffer, 0, 8) < 8) break
                        ((extBuffer[0].toLong() and 0xFF) shl 56) or
                                ((extBuffer[1].toLong() and 0xFF) shl 48) or
                                ((extBuffer[2].toLong() and 0xFF) shl 40) or
                                ((extBuffer[3].toLong() and 0xFF) shl 32) or
                                ((extBuffer[4].toLong() and 0xFF) shl 24) or
                                ((extBuffer[5].toLong() and 0xFF) shl 16) or
                                ((extBuffer[6].toLong() and 0xFF) shl 8) or
                                (extBuffer[7].toLong() and 0xFF)
                    } else if (atomSize == 0L) {
                        // Atom extends to end of file
                        break
                    } else {
                        atomSize
                    }

                    // Skip to next atom
                    val skipBytes = actualSize - 8 - (if (atomSize == 1L) 8 else 0)
                    if (skipBytes > 0) {
                        inputStream.skip(skipBytes)
                    }
                    position += actualSize
                }

                // If we only found one of them, determine based on what we found
                return when {
                    moovPosition >= 0 && mdatPosition < 0 -> true  // moov found, no mdat yet
                    moovPosition < 0 && mdatPosition >= 0 -> false // mdat found first, no moov
                    else -> null // Neither found or couldn't determine
                }
            }
        } catch (e: Exception) {
            return null
        }
    }

}
