package kr.suhsaechan.ballpen_shot

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var analysisContinuationChannel: AnalysisContinuationChannel? = null
    private var memoryBudgetChannel: MemoryBudgetChannel? = null
    private var sharedVideoChannel: SharedVideoChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // JVM 미처리 예외 스택 기록 (#281, 엔진·플러그인 시작 전에 설치)
        UncaughtCrashRecorder.install(this)
        super.onCreate(savedInstanceState)
        // 공유로 처음 켜진 경우 (#332, 화면 복원이면 이미 받은 인텐트라 제외)
        if (savedInstanceState == null) sharedVideoChannel?.receive(intent)
    }

    // 켜져 있는 앱에 공유한 경우 (#332)
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        sharedVideoChannel?.receive(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 앱 설정 열기·시스템 값 읽기 채널 (lib/core/config/native_channel_names.dart 의 appSettings)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_SETTINGS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    OPEN_APP_SETTINGS_METHOD -> {
                        openAppDetailsSettings()
                        result.success(null)
                    }
                    IS_ANIMATION_REMOVED_METHOD -> result.success(isAnimationRemoved())
                    else -> result.notImplemented()
                }
            }
        // 기기 상태 읽기 채널 (#184, 테스트 빌드 현장 디버깅에서만 호출)
        DeviceStatusChannel.register(this, flutterEngine.dartExecutor.binaryMessenger)
        // 직전 프로세스 종료 사유 채널 (#198, 정식 빌드도 재시도 판정에 사용)
        ProcessExitChannel.register(this, flutterEngine.dartExecutor.binaryMessenger)
        // 영상 프레임 순차 읽기 채널 (#197, 자동 감지 프레임 읽기)
        VideoFrameReaderChannel.register(flutterEngine.dartExecutor.binaryMessenger)
        // 기기 메모리 예산 채널 (#223, 분석 속도 값 등급·메모리 경고)
        memoryBudgetChannel = MemoryBudgetChannel(this).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }
        // 공유받은 영상 채널 (#332)
        sharedVideoChannel = SharedVideoChannel(this).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }
        // 내보내기 전 HLG 변환 채널 (#531)
        HlgSdrConverter(this).register(flutterEngine.dartExecutor.binaryMessenger)
        // 앱 밖 분석 채널 (#152)
        analysisContinuationChannel = AnalysisContinuationChannel(this).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }
    }

    // 엔진이 끝나면 분석도 끝나 서비스를 남기지 않음
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        analysisContinuationChannel?.unregister()
        analysisContinuationChannel = null
        memoryBudgetChannel?.unregister()
        memoryBudgetChannel = null
        sharedVideoChannel?.unregister()
        sharedVideoChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (analysisContinuationChannel?.onRequestPermissionsResult(requestCode) == true) return
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    // '애니메이션 제거' 여부: Flutter 가 콜드 스타트에서 놓칠 수 있어 직접 읽음 (#751)
    private fun isAnimationRemoved(): Boolean =
        Settings.Global.getFloat(contentResolver, Settings.Global.TRANSITION_ANIMATION_SCALE, 1f) == 0f

    // 이 앱의 앱 정보 화면 (권한 항목이 있는 곳)
    private fun openAppDetailsSettings() {
        val intent = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", packageName, null),
        )
        startActivity(intent)
    }

    private companion object {
        const val APP_SETTINGS_CHANNEL = "kr.suhsaechan.ballpen_shot/app_settings"
        const val OPEN_APP_SETTINGS_METHOD = "openAppSettings"
        const val IS_ANIMATION_REMOVED_METHOD = "isAnimationRemoved"
    }
}
