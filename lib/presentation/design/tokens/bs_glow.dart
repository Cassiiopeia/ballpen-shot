import 'package:flutter/painting.dart';

import 'package:ballpen_shot/presentation/design/tokens/bs_scene_colors.dart';

/// 은은한 빛 번짐·그림자 토큰: 영상 위 선택 고리, 손잡이·현재 위치 점, 저장 완료 카드 (판·버튼에는 쓰지 않음)
abstract final class BsGlow {
  static const Color _white12 = Color(0x1fffffff);
  static const Color _white18 = Color(0x2effffff);
  static const Color _white55 = Color(0x8cffffff);

  // 선택 고리(타일·견본): 0 0 16 흰 18%
  static const List<BoxShadow> selectionRing = <BoxShadow>[
    BoxShadow(color: _white18, blurRadius: 16),
  ];

  // 세그먼트 선택 칸: 0 0 10 흰 12%
  static const List<BoxShadow> segment = <BoxShadow>[
    BoxShadow(color: _white12, blurRadius: 10),
  ];

  // 슬라이더 손잡이·현재 위치 점: 0 0 10 흰 55%
  static const List<BoxShadow> handle = <BoxShadow>[
    BoxShadow(color: _white55, blurRadius: 10),
  ];

  // 탭 표시 선 빛 번짐: 0 0 10 흰 60%
  static const List<BoxShadow> tabIndicator = <BoxShadow>[
    BoxShadow(color: Color(0x99ffffff), blurRadius: 10),
  ];

  // 저장 완료 영상 카드 그림자: 0 0 24 검정
  static const List<BoxShadow> savedCard = <BoxShadow>[
    BoxShadow(color: BsSceneColors.shadow, blurRadius: 24),
  ];

  // 선택 눈금·점 맥동: 약하게 <-> 강하게 (캔버스에 직접 그릴 때 번짐 반경과 세기)
  static const double markerBlurRadius = 8;
  static const double markerRestAlpha = 0.5;
  static const double markerPeakAlpha = 0.95;

  // 손잡이 빛 번짐 반경·색 (캔버스에 직접 그릴 때)
  static const Color handleColor = _white55;
  static const double handleBlurRadius = 10;
}
