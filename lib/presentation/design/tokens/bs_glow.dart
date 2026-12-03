import 'package:flutter/painting.dart';

/// 은은한 빛 번짐 토큰: 주 버튼, 선택 고리, 손잡이·현재 위치 점 (채움·광택 없이 빛만)
abstract final class BsGlow {
  static const Color _white16 = Color(0x29ffffff);
  static const Color _white8 = Color(0x14ffffff);
  static const Color _white12 = Color(0x1fffffff);
  static const Color _white18 = Color(0x2effffff);
  static const Color _white55 = Color(0x8cffffff);

  // 주 버튼 아래 옅은 빛: 0 0 22 흰 16% + 0 6 24 흰 8%
  static const List<BoxShadow> primaryButton = <BoxShadow>[
    BoxShadow(color: _white16, blurRadius: 22),
    BoxShadow(color: _white8, blurRadius: 24, offset: Offset(0, 6)),
  ];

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

  // 재생 버튼 숨쉬기: 0 0 18 흰 16% <-> 0 0 30 흰 34%
  static const List<BoxShadow> playButtonRest = <BoxShadow>[
    BoxShadow(color: _white16, blurRadius: 18),
  ];
  static const List<BoxShadow> playButtonPeak = <BoxShadow>[
    BoxShadow(color: Color(0x57ffffff), blurRadius: 30),
  ];

  // 탭 표시 선 빛 번짐: 0 0 10 흰 60%
  static const List<BoxShadow> tabIndicator = <BoxShadow>[
    BoxShadow(color: Color(0x99ffffff), blurRadius: 10),
  ];

  // 선택 눈금·점 맥동: 약하게 <-> 강하게 (캔버스에 직접 그릴 때 번짐 반경과 세기)
  static const double markerBlurRadius = 8;
  static const double markerRestAlpha = 0.5;
  static const double markerPeakAlpha = 0.95;

  // 손잡이 빛 번짐 반경·색 (캔버스에 직접 그릴 때)
  static const Color handleColor = _white55;
  static const double handleBlurRadius = 10;
}
