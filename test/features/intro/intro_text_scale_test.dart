import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';
import 'package:ballpen_shot/core/preferences/debug_mode_notifier.dart';
import 'package:ballpen_shot/features/intro/presentation/pages/intro_page.dart';

/// 좁은 폰과 큰 폰 (논리 픽셀)
const List<Size> _screenSizes = <Size>[Size(375, 667), Size(430, 932)];
const List<double> _textScales = <double>[1, 1.3, 1.6, 2];

void main() {
  testWidgets('첫 실행 소개: 큰 글자에서도 두 쪽이 넘치지 않음 (#506)', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final Size size in _screenSizes) {
      for (final double scale in _textScales) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              appPreferenceStoreProvider.overrideWithValue(
                MemoryAppPreferenceStore(),
              ),
            ],
            child: MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(scale),
                  disableAnimations: true,
                ),
                child: IntroPage(
                  finishLabel: '확인',
                  onFinished: () {},
                  onSkipped: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '장면 쪽 $size x$scale');
        await tester.tap(find.text('다음'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '질문 쪽 $size x$scale');
      }
    }
  });
}
