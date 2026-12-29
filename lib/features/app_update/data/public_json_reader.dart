import 'dart:convert';
import 'dart:io';

/// 공개 주소의 JSON 읽기 (인증 없음). 실패·시간 초과·형식 오류는 null
typedef PublicJsonReader = Future<Object?> Function(Uri address);

// 조회 대기 상한: 늦게 튀어나오는 안내를 막음
const Duration _lookupTimeout = Duration(seconds: 5);

Future<Object?> readPublicJson(Uri address) async {
  final HttpClient client = HttpClient()..connectionTimeout = _lookupTimeout;
  try {
    return await _read(client, address).timeout(_lookupTimeout);
  } catch (_) {
    // 오프라인·조회 실패는 조용히 넘어감
    return null;
  } finally {
    client.close(force: true);
  }
}

Future<Object?> _read(HttpClient client, Uri address) async {
  final HttpClientRequest request = await client.getUrl(address);
  final HttpClientResponse response = await request.close();
  if (response.statusCode != HttpStatus.ok) return null;
  return jsonDecode(await response.transform(utf8.decoder).join());
}
