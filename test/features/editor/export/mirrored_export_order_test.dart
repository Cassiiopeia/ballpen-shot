import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/features/editor/data/pro_video_editor_export_engine.dart';

void main() {
  // #484 회귀: Apple 합성기에서 뒤집기 + 축소 저장이 화면 반을 검게 만들지 않도록 순서 옵션 고정
  test('mirrored export flips the video before overlay on Apple only', () {
    final List<(bool, TargetPlatform, bool)> rows =
        <(bool, TargetPlatform, bool)>[
          (true, TargetPlatform.iOS, true),
          (false, TargetPlatform.iOS, false),
          (true, TargetPlatform.android, false),
        ];
    for (final (bool isMirrored, TargetPlatform platform, bool expected)
        in rows) {
      expect(
        ProVideoEditorExportEngine.shouldFlipBeforeOverlay(
          isMirrored: isMirrored,
          platform: platform,
        ),
        expected,
        reason: 'mirrored=$isMirrored ${platform.name}',
      );
    }
  });
}
