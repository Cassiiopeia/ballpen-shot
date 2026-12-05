import 'swing_audio_source.dart';
import 'swing_color_region_source.dart';
import 'swing_frame_read_planner.dart';
import 'swing_frame_source.dart';
import 'swing_scene_source.dart';

/// 영상 파일 하나를 모든 읽기 계약으로 읽는 소스: 프레임(분석·원본 영역·컬러 영역·장면), 오디오, 읽기 예고
abstract interface class SwingVideoFileSource
    implements
        SwingFrameSource,
        SwingAudioSource,
        SwingColorRegionSource,
        SwingSceneSource,
        SwingFrameReadPlanner {}
