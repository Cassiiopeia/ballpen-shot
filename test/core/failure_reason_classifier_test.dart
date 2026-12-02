import 'dart:async';
import 'dart:io';

import 'package:ballpen_shot/core/failure/failure_reason.dart';
import 'package:ballpen_shot/core/format/percent_label_formatter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FailureReasonClassifier', () {
    test('예외 종류별로 사유를 나눔', () {
      final Map<Object, FailureReason> expectedReasonByError =
          <Object, FailureReason>{
            const FileSystemException('denied'): FailureReason.fileAccess,
            const FormatException('bad json'): FailureReason.invalidData,
            StateError('not ready'): FailureReason.invalidState,
            PlatformException(code: 'channel'): FailureReason.platformCall,
            MissingPluginException(): FailureReason.platformCall,
            TimeoutException('slow'): FailureReason.timeout,
            ArgumentError('other'): FailureReason.unknown,
          };
      expectedReasonByError.forEach((Object error, FailureReason reason) {
        expect(
          FailureReasonClassifier.classify(error),
          reason,
          reason: '$error',
        );
      });
    });
  });

  group('PercentLabelFormatter', () {
    test('비율을 반올림한 백분율 문구로 바꿈', () {
      expect(PercentLabelFormatter.format(0), '0%');
      expect(PercentLabelFormatter.format(0.456), '46%');
      expect(PercentLabelFormatter.format(1), '100%');
    });
  });
}
