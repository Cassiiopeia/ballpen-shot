import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/logging/app_logger.dart';
import 'package:ballpen_shot/core/logging/log_value_sanitizer.dart';

void main() {
  setUp(() {
    AppLogger.clearForTest();
    AppLogger.clock = () => DateTime(2026, 12, 2, 9, 5, 7, 42);
  });

  test('로그 한 줄: 시각, 단계 글자, [기능 동작] 본문', () {
    AppLogger.info('auto track run', 'started');
    expect(AppLogger.recentLines(), <String>[
      '09:05:07.042 I [auto track run] started',
    ]);
  });

  test('오류 로그는 단계 E와 원인을 붙임', () {
    AppLogger.error('auto track run', 'failed', error: 'timed out');
    expect(
      AppLogger.recentLines().single,
      '09:05:07.042 E [auto track run] failed : timed out',
    );
  });

  test('링 버퍼는 용량을 넘으면 오래된 로그부터 버림', () {
    for (int index = 0; index < AppLogger.bufferCapacity + 5; index++) {
      AppLogger.info('test', 'line $index');
    }
    final List<String> lines = AppLogger.recentLines();
    expect(lines, hasLength(AppLogger.bufferCapacity));
    expect(lines.first, endsWith('line 5'));
    expect(lines.last, endsWith('line ${AppLogger.bufferCapacity + 4}'));
  });

  test('recentLines는 최근 N줄만 돌려줌', () {
    for (int index = 0; index < 5; index++) {
      AppLogger.info('test', 'line $index');
    }
    final List<String> lines = AppLogger.recentLines(maximumCount: 2);
    expect(lines, hasLength(2));
    expect(lines.last, endsWith('line 4'));
  });

  group('LogValueSanitizer', () {
    test('폴더 경로는 가리고 파일 이름만 남김', () {
      expect(
        LogValueSanitizer.sanitize(
          'open /var/mobile/Media/DCIM/swing.mp4 failed',
        ),
        'open <dir>/swing.mp4 failed',
      );
    });

    test('이메일은 가림', () {
      expect(
        LogValueSanitizer.sanitize('a.b@example.com sent'),
        '<email> sent',
      );
    });

    test('제어문자·줄바꿈·한글은 ?로 바꿔 한 줄로 만듦', () {
      expect(LogValueSanitizer.sanitize('a\nb\tc 한'), 'a?b?c ?');
    });

    test('길이 제한을 넘으면 자름', () {
      final String cleaned = LogValueSanitizer.sanitize('a' * 1000);
      expect(cleaned.length, LogValueSanitizer.maximumLength + 3);
      expect(cleaned, endsWith('...'));
    });

    test('영상 설명은 확장자만 남김', () {
      expect(LogValueSanitizer.describeVideoFile('/a/b/내 스윙.mp4'), 'video.mp4');
      expect(LogValueSanitizer.describeVideoFile('/a.b/noextension'), 'video');
    });

    test('로거 경유 시 외부 입력이 정리되어 기록됨', () {
      AppLogger.error('t', 'x', error: 'bad\r\n/home/user/secret/clip.mov');
      expect(AppLogger.recentLines().single, isNot(contains('secret')));
      expect(AppLogger.recentLines().single, isNot(contains('\n')));
    });
  });
}
