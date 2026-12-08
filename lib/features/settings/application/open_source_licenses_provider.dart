import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 패키지 이름 > 라이선스 본문들 (이름 순)
final openSourceLicensesProvider =
    FutureProvider.autoDispose<Map<String, List<String>>>((Ref ref) async {
      final Map<String, List<String>> textsByPackage = <String, List<String>>{};
      await for (final LicenseEntry entry in LicenseRegistry.licenses) {
        final String licenseText = entry.paragraphs
            .map((LicenseParagraph paragraph) => paragraph.text)
            .join('\n\n');
        for (final String packageName in entry.packages) {
          textsByPackage
              .putIfAbsent(packageName, () => <String>[])
              .add(licenseText);
        }
      }
      return <String, List<String>>{
        for (final String packageName in textsByPackage.keys.toList()..sort())
          packageName: textsByPackage[packageName]!,
      };
    });
