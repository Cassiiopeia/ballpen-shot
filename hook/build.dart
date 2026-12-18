import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

/// 화면 정렬 C 코드 빌드 (#509): 앱 빌드·flutter test 가 대상 플랫폼마다 실행
Future<void> main(List<String> arguments) async {
  await build(arguments, (BuildInput input, BuildOutputBuilder output) async {
    if (!input.config.buildCodeAssets) return;
    await CBuilder.library(
      name: 'align_kernels',
      // @Native 선언이 있는 Dart 파일 (lib 기준)
      assetName: 'features/auto_track/domain/align_kernels_native.dart',
      sources: <String>['native/align_kernels.c'],
      // 곱셈·덧셈 합치기와 빠른 수학 끔: Dart 와 마지막 비트까지 같게
      flags: <String>['-O3', '-ffp-contract=off', '-fno-fast-math'],
      libraries: <String>[if (input.config.code.targetOS == OS.android) 'm'],
    ).run(input: input, output: output);
  });
}
