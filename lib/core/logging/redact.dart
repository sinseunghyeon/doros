/// 진단 로그·오류 보고에 넣기 전에 민감한 값을 가린다 (순수 Dart).
///
/// - 6자리 숫자: 무선 디버깅 페어링 코드
/// - `token=…`, `secret: …`, `password=…`, `api_key=…`, `dsn=…`, `Authorization: …` 같은 키-값
/// - `Bearer …` 토큰
/// - 숫자와 글자가 섞여 32자 이상 이어지는 base64/hex 덩어리 (키·인증서 조각)
library;

const String kRedacted = '******';

final RegExp _sixDigits = RegExp(r'(?<!\d)\d{6}(?!\d)');
final RegExp _keyValue = RegExp(
  r'\b(token|access[_-]?token|refresh[_-]?token|secret|password|passwd|api[_-]?key|dsn|authorization|auth|cookie|session)\b(\s*[:=]\s*)("[^"]*"|\S+)',
  caseSensitive: false,
);
final RegExp _bearer = RegExp(r'\bBearer\s+\S+', caseSensitive: false);
final RegExp _longBlob = RegExp(r'[A-Za-z0-9+/_=-]{32,}');
final RegExp _digit = RegExp(r'\d');
final RegExp _letter = RegExp(r'[A-Za-z]');

/// [input] 의 민감한 값을 [kRedacted] 로 바꾼다.
String redactSensitive(String input) {
  if (input.isEmpty) return input;
  var s = input.replaceAllMapped(
      _keyValue, (m) => '${m.group(1)}${m.group(2)}$kRedacted');
  s = s.replaceAll(_bearer, 'Bearer $kRedacted');
  // 시간대 ID(America/Argentina/…)처럼 글자만 긴 값은 남기고, 숫자와 글자가 섞인 덩어리만 가린다
  s = s.replaceAllMapped(_longBlob, (m) {
    final v = m.group(0)!;
    return v.contains(_digit) && v.contains(_letter) ? kRedacted : v;
  });
  s = s.replaceAll(_sixDigits, kRedacted);
  return s;
}
