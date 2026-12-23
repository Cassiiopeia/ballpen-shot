import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

/// C 코드 빌드: 화면 정렬 (#509), ONNX Runtime 직접 호출·프레임 화소 포장 (#675)
/// : 앱 빌드·flutter test 가 대상 플랫폼마다 실행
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
    // ONNX Runtime 직접 호출은 안드로이드만 (#675): 다른 플랫폼은 플러그인 경로
    if (input.config.code.targetOS != OS.android) return;
    // 프레임 화소 포장 (#675): Kotlin 이 System.loadLibrary 로 부름 (Dart 선언 없음)
    await CBuilder.library(
      name: 'frame_pack',
      assetName: 'native/frame_pack',
      sources: <String>['native/frame_pack.c'],
      flags: <String>['-O3'],
    ).run(input: input, output: output);
    await CBuilder.library(
      name: 'ort_bridge',
      assetName: 'features/auto_track/data/ort_bridge_native.dart',
      sources: <String>['native/ort_bridge.c'],
      flags: <String>['-O2'],
      libraries: <String>['dl'],
    ).run(input: input, output: output);
  });
}
