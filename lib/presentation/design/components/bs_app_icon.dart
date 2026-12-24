import 'package:flutter/widgets.dart';

import '../tokens/bs_radius.dart';

/// 앱 아이콘 그림 (원본 brand/app_icon_master.png 의 생성본, 장식용)
class BsAppIcon extends StatelessWidget {
  const BsAppIcon({super.key, required this.size});

  static const String _assetPath = 'assets/brand/app_icon.png';

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(BsRadius.sm),
        child: Image.asset(_assetPath, width: size, height: size),
      ),
    );
  }
}
