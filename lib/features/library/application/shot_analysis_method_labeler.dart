import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ballpen_shot/l10n/app_localizations.dart';

/// 분석 방식 결과 키 > 화면 이름 (모르는 키면 null)
typedef ShotAnalysisMethodLabeler =
    String? Function(AppLocalizations texts, String methodKey);

/// 정보 보기 분석 방식 이름: 보관함은 분석 기능을 모르므로 앱 시작점(main.dart)이 분석 방식 문구로 덮어씀, 기본은 줄 생략
final shotAnalysisMethodLabelerProvider = Provider<ShotAnalysisMethodLabeler>(
  (Ref ref) =>
      (AppLocalizations texts, String methodKey) => null,
);
