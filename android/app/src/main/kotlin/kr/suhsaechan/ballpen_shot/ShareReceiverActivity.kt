package kr.suhsaechan.ballpen_shot

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Bundle

/**
 * 다른 앱 공유 받기 창구 (#332): 공유 인텐트 > MainActivity 로 영상 주소 전달 > 바로 닫힘 (화면 없음)
 * MainActivity 가 직접 받으면 보낸 앱의 작업 위에 두 번째 화면·엔진이 생겨, 앱 자신의 작업으로 넘김
 */
class ShareReceiverActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val videoUris = readSharedUris(intent)
        if (videoUris.isNotEmpty()) forwardToMainActivity(videoUris)
        finish()
    }

    @Suppress("DEPRECATION")
    private fun readSharedUris(shareIntent: Intent): ArrayList<Uri> = when (shareIntent.action) {
        Intent.ACTION_SEND ->
            ArrayList(listOfNotNull(shareIntent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)))
        Intent.ACTION_SEND_MULTIPLE ->
            ArrayList(shareIntent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty().filterNotNull())
        else -> ArrayList()
    }

    // 런처와 같은 action·category: 이 인텐트로 처음 켜져도 아이콘을 누르면 같은 화면으로 돌아옴
    private fun forwardToMainActivity(videoUris: ArrayList<Uri>) {
        val forwardIntent = Intent(this, MainActivity::class.java)
            .setAction(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP,
            )
            .putParcelableArrayListExtra(SharedVideoChannel.EXTRA_SHARED_VIDEO_URIS, videoUris)
        // 읽기 허락을 MainActivity 로 이어 줌 (clipData 에 담긴 주소에만 적용)
        val clipData = ClipData.newRawUri(null, videoUris.first())
        videoUris.drop(1).forEach { clipData.addItem(ClipData.Item(it)) }
        val grantingIntent = Intent(forwardIntent).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        grantingIntent.clipData = clipData
        try {
            startActivity(grantingIntent)
        } catch (error: SecurityException) {
            // 보낸 앱이 읽기 허락을 주지 않음: 그대로 넘겨 복사 실패 안내
            startActivity(forwardIntent)
        }
    }
}
