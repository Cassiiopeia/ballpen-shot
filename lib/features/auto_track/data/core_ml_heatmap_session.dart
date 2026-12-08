import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'package:ballpen_shot/core/config/native_channel_names.dart';

/// 고정 크기 CoreML 히트맵 세션 (#320, iOS): 한 변 이하 입력만 받음 > 네이티브가 0 채움·추론·잘라 냄
/// 메서드·키는 ios HeatmapCoreMlChannel.swift 와 같아야 함, 실패는 PlatformException 으로 던짐 (호출자가 CPU 로 돌아감)
class CoreMlHeatmapSession {
  CoreMlHeatmapSession({required this.modelAsset, required this.side});

  // 높이·너비를 한 변으로 고정한 모델 (tool/models/fix_heatmap_model_size.py)
  final String modelAsset;
  // 고정 크기 한 변 (화소)
  final int side;

  static const MethodChannel _channel = MethodChannel(
    NativeChannelNames.heatmapCoreMl,
  );
  bool _isCreated = false;

  /// 이 세션이 받는 크기 (한 변 이하)
  bool canPredict({required int height, required int width}) =>
      height <= side && width <= side;

  /// 처음이면 세션 생성 > 히트맵 [height x width]
  Future<Float32List> predict(
    Float32List frames, {
    required int height,
    required int width,
  }) async {
    if (!_isCreated) {
      await _channel.invokeMethod<void>('createSession', <String, Object>{
        'asset': modelAsset,
        'side': side,
      });
      _isCreated = true;
    }
    final Float32List? heatmap = await _channel.invokeMethod<Float32List>(
      'predict',
      <String, Object>{'frames': frames, 'height': height, 'width': width},
    );
    if (heatmap == null || heatmap.length != height * width) {
      throw StateError('core ml heatmap size mismatch');
    }
    return heatmap;
  }

  /// 네이티브 세션 닫기 (만든 적 없으면 그대로, 닫기 실패는 무시)
  Future<void> close() async {
    if (!_isCreated) return;
    _isCreated = false;
    try {
      await _channel.invokeMethod<void>('closeSession');
    } on Object {
      // 이미 닫힌 세션은 정리할 것 없음
    }
  }
}
