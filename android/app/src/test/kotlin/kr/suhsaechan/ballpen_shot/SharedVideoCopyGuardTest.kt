package kr.suhsaechan.ballpen_shot

import org.junit.Assert.assertEquals
import org.junit.Test

class SharedVideoCopyGuardTest {
    @Test
    fun errorOnOneVideoKeepsTheOthers() {
        val failedSources = mutableListOf<String>()
        val copiedPaths = copyEachSource(
            listOf("first", "second", "third"),
            copyOne = { _, source -> if (source == "second") throw OutOfMemoryError() else "/copy/$source" },
            onFailure = { position, source, _ -> failedSources.add("$position:$source") },
        )
        assertEquals(listOf("/copy/first", "/copy/third"), copiedPaths)
        assertEquals(listOf("1:second"), failedSources)
    }

    @Test
    fun errorOutsideOneVideoMarksAllFailed() {
        val result = copyResultOrAllFailed(3, onFailure = {}) { throw OutOfMemoryError() }
        assertEquals(emptyList<String>(), result.videoPaths)
        assertEquals(0, result.rejectedCount)
        assertEquals(3, result.failedCount)
    }
}
