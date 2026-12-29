import 'dart:convert';

import 'package:ballpen_shot/core/preferences/app_preference_store.dart';

import '../domain/app_update_policy.dart';
import '../domain/release_reasons.dart';
import 'public_json_reader.dart';

// 레포의 공개 원본 (main 브랜치). 비공개·이름 변경으로 못 읽으면 빈 값
const String _repositoryRawBase =
    'https://raw.githubusercontent.com/Cassiiopeia/ballpen-shot/main';
final Uri _policyAddress = Uri.parse('$_repositoryRawBase/app_update.json');
final Uri _changelogAddress = Uri.parse('$_repositoryRawBase/CHANGELOG.json');

// preferences.json: 하루 동안 다시 쓰는 읽은 결과 ({"day":"yyyy-MM-dd","body":...})
const String _policyCacheKey = 'appUpdatePolicyCache';
const String _reasonsCacheKey = 'appUpdateReasonsCache';

/// 새 판 안내의 원본 문서 읽기: 하루 한 번만 받고, 실패한 결과는 남기지 않음
class ReleaseDocuments {
  const ReleaseDocuments({
    required this.preferences,
    this.readJson = readPublicJson,
    this.readNow = DateTime.now,
  });

  final AppPreferenceStore preferences;
  final PublicJsonReader readJson;
  final DateTime Function() readNow;

  Future<AppUpdatePolicy> readPolicy() async => AppUpdatePolicy.fromJson(
    await _readDaily(_policyCacheKey, () => readJson(_policyAddress)),
  );

  /// 필수 판정: 저장본이 필수라고 할 때만 새로 받아 다시 확인 (꺼진 스위치가 저장본으로 남지 않게)
  Future<bool> isRequired(bool Function(AppUpdatePolicy policy) judge) async {
    if (!judge(await readPolicy())) return false;
    return judge(AppUpdatePolicy.fromJson(await readJson(_policyAddress)));
  }

  /// 설치한 판 다음 판의 이유 줄 (원본이 커서 뽑은 줄만 저장)
  Future<List<String>> readReasons(String installedVersion) async {
    final Object? reasons = await _readDaily(
      '$_reasonsCacheKey.$installedVersion',
      () async {
        final Object? changelog = await readJson(_changelogAddress);
        return changelog == null
            ? null
            : reasonsFromChangelog(changelog, installedVersion);
      },
    );
    return reasons is List
        ? reasons.whereType<String>().toList(growable: false)
        : const <String>[];
  }

  /// 오늘 저장본 > 새로 받아 저장 (저장 실패·깨진 저장본은 받기로 넘어감)
  Future<Object?> _readDaily(
    String cacheKey,
    Future<Object?> Function() load,
  ) async {
    final String today = readNow().toIso8601String().split('T').first;
    try {
      final String? stored = await preferences.readString(cacheKey);
      final Object? cache = stored == null ? null : jsonDecode(stored);
      if (cache is Map && cache['day'] == today) return cache['body'];
    } on FormatException {
      // 깨진 저장본은 다시 받음
    }
    final Object? body = await load();
    if (body != null) {
      await preferences.writeString(
        cacheKey,
        jsonEncode(<String, Object?>{'day': today, 'body': body}),
      );
    }
    return body;
  }
}
