package kr.suhsaechan.ballpen_shot

// 공유 영상 복사의 실패 경계: 복사 스레드를 빠져나간 Throwable 은 앱 종료라 모두 실패 수로 바꿈 (#518)

/** 영상 하나씩 복사: 실패한 영상은 알리고 다음으로, 성공한 사본 경로만 반환 */
internal fun <S> copyEachSource(
    sources: List<S>,
    copyOne: (Int, S) -> String,
    onFailure: (Int, S, Throwable) -> Unit,
): List<String> {
    val copiedPaths = mutableListOf<String>()
    sources.forEachIndexed { position, source ->
        try {
            copiedPaths.add(copyOne(position, source))
        } catch (error: Throwable) {
            onFailure(position, source, error)
        }
    }
    return copiedPaths
}

/** 복사 전체의 마지막 경계: 실패하면 전부 실패로 된 결과 (화면이 가져오기 실패 안내를 띄움) */
internal fun copyResultOrAllFailed(
    videoCount: Int,
    onFailure: (Throwable) -> Unit,
    copy: () -> SharedVideoCopyResult,
): SharedVideoCopyResult = try {
    copy()
} catch (error: Throwable) {
    onFailure(error)
    SharedVideoCopyResult(emptyList(), 0, videoCount)
}
