import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;

/// 지금 화면에서 누를 수 있는 요소의 Semantics 이름 점검: Maestro·시뮬레이터 조작 대상 목록
/// 조작 요소 기준 4개: 누르기, 길게 누르기, 값 조절(슬라이더), 글자 입력
abstract final class DevScreenNameReport {
  // 이름 없는 요소 표시 (Maestro 로 이름으로 누를 수 없음)
  static const String unnamedMark = '(이름 없음)';

  /// Semantics 켜기 > 한 프레임 그림 > 조작 요소 수집 > 끄기
  static Future<String> buildFromCurrentScreen() async {
    final SemanticsHandle semanticsHandle = SemanticsBinding.instance
        .ensureSemantics();
    try {
      await WidgetsBinding.instance.endOfFrame;
      final List<String> elementLines = <String>[
        for (final RenderView view in RendererBinding.instance.renderViews)
          ..._collectElementLines(
            view.owner?.semanticsOwner?.rootSemanticsNode,
          ),
      ];
      return _toReportText(elementLines);
    } finally {
      semanticsHandle.dispose();
    }
  }

  static List<String> _collectElementLines(SemanticsNode? rootNode) {
    final List<String> elementLines = <String>[];
    void visit(SemanticsNode node) {
      final SemanticsData semanticsData = node.getSemanticsData();
      if (_isInteractive(semanticsData)) {
        elementLines.add(_toElementLine(semanticsData));
      }
      node.visitChildren((SemanticsNode child) {
        visit(child);
        return true;
      });
    }

    if (rootNode != null) visit(rootNode);
    return elementLines;
  }

  static bool _isInteractive(SemanticsData semanticsData) =>
      semanticsData.hasAction(SemanticsAction.tap) ||
      semanticsData.hasAction(SemanticsAction.longPress) ||
      semanticsData.hasAction(SemanticsAction.increase) ||
      semanticsData.flagsCollection.isTextField;

  /// 한 줄: 이름 [값] (동작 목록)
  static String _toElementLine(SemanticsData semanticsData) {
    final String label = semanticsData.label.trim();
    final String valueText = semanticsData.value.trim();
    final List<String> actionNames = <String>[
      if (semanticsData.hasAction(SemanticsAction.tap)) 'tap',
      if (semanticsData.hasAction(SemanticsAction.longPress)) 'longPress',
      if (semanticsData.hasAction(SemanticsAction.increase)) 'adjust',
      if (semanticsData.flagsCollection.isTextField) 'text',
    ];
    return '${label.isEmpty ? unnamedMark : label}'
        '${valueText.isEmpty ? '' : ' [$valueText]'} (${actionNames.join(', ')})';
  }

  /// 머리 줄(전체 수·이름 없음 수) + 요소 줄
  static String _toReportText(List<String> elementLines) {
    final int unnamedCount = elementLines
        .where((String line) => line.startsWith(unnamedMark))
        .length;
    return <String>[
      'screen elements: ${elementLines.length}, unnamed: $unnamedCount',
      ...elementLines,
    ].join('\n');
  }
}
