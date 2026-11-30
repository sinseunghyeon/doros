import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/logging/redact.dart';

/// 진단 로그 최대 줄 수 (넘치면 오래된 줄부터 버린다)
const int kMaxDiagnosticLogLines = 400;

/// 진단 로그 prefs 키
abstract final class DiagnosticLogKeys {
  static const lines = 'doros.diagnostic_log';
}

/// 진단 로그 저장소 (M5: 원본은 Dart).
///
/// - 이 기기에만 저장한다. 외부로 보내지 않는다 (Sentry 제거).
/// - 저장 전에 페어링 코드·토큰을 가린다 ([redactSensitive]).
/// - 네이티브(부팅·Wi-Fi·위젯·crew 적용)가 쌓은 줄은 `DevicePlatform.drainNativeLog` 로 가져와 [appendNative].
/// - Riverpod 을 모르는 순수 클래스라 위젯 백그라운드 isolate 에서도 그대로 만든다.
abstract class DiagnosticLogRepository {
  /// 지금 줄 전체 (오래된 것 → 최신)
  List<String> lines();

  /// 줄이 바뀔 때마다 전체 줄 (같은 isolate 안의 쓰기·reload 로 달라졌을 때)
  Stream<List<String>> get changes;

  /// Dart 쪽 진단 묶음. 시각 머리줄(`─── MM-dd HH:mm:ss ───`)을 붙인다.
  Future<void> append(List<String> lines, {DateTime? at});

  /// 네이티브에서 꺼낸 줄 (이미 머리줄이 있으므로 그대로 붙인다)
  Future<void> appendNative(List<String> lines);

  Future<void> clear();

  /// 다른 isolate(위젯 콜백)가 쓴 줄을 다시 읽는다 (앱 복귀 때)
  Future<void> reload();
}

String _two(int v) => v.toString().padLeft(2, '0');

/// `─── 11-30 13:22:01 ───`
String diagnosticHeader(DateTime t) =>
    '─── ${_two(t.month)}-${_two(t.day)} ${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)} ───';

List<String> _clean(Iterable<String> lines) => [
      for (final l in lines)
        if (l.trim().isNotEmpty) redactSensitive(l.trimRight()),
    ];

List<String> _cap(List<String> lines) => lines.length > kMaxDiagnosticLogLines
    ? lines.sublist(lines.length - kMaxDiagnosticLogLines)
    : lines;

abstract class _BaseDiagnosticLogRepository implements DiagnosticLogRepository {
  _BaseDiagnosticLogRepository(this._now);

  final DateTime Function() _now;
  final _changes = StreamController<List<String>>.broadcast();

  @override
  Stream<List<String>> get changes => _changes.stream;

  void _notify() {
    if (!_changes.isClosed) _changes.add(List.unmodifiable(lines()));
  }

  Future<void> _store(List<String> lines);

  @override
  Future<void> append(List<String> lines, {DateTime? at}) async {
    final add = _clean(lines);
    if (add.isEmpty) return;
    await _store(_cap([...this.lines(), diagnosticHeader(at ?? _now()), ...add]));
    _notify();
  }

  @override
  Future<void> appendNative(List<String> lines) async {
    final add = _clean(lines);
    if (add.isEmpty) return;
    await _store(_cap([...this.lines(), ...add]));
    _notify();
  }

  @override
  Future<void> clear() async {
    if (lines().isEmpty) return;
    await _store(const []);
    _notify();
  }

  Future<void> dispose() => _changes.close();
}

/// `shared_preferences` 구현 (문자열 목록 키 하나)
class SharedPreferencesDiagnosticLogRepository
    extends _BaseDiagnosticLogRepository {
  SharedPreferencesDiagnosticLogRepository._(this._prefs, DateTime Function() now)
      : super(now);

  final SharedPreferences _prefs;

  static Future<SharedPreferencesDiagnosticLogRepository> open({
    SharedPreferences? prefs,
    DateTime Function()? now,
  }) async =>
      SharedPreferencesDiagnosticLogRepository._(
          prefs ?? await SharedPreferences.getInstance(), now ?? DateTime.now);

  @override
  List<String> lines() =>
      _prefs.getStringList(DiagnosticLogKeys.lines) ?? const [];

  @override
  Future<void> _store(List<String> lines) async {
    final ok = lines.isEmpty
        ? await _prefs.remove(DiagnosticLogKeys.lines)
        : await _prefs.setStringList(DiagnosticLogKeys.lines, lines);
    if (!ok) throw StateError('진단 로그 저장 실패');
  }

  @override
  Future<void> reload() async {
    final before = lines();
    await _prefs.reload();
    final after = lines();
    if (before.length != after.length ||
        (after.isNotEmpty && before.last != after.last)) {
      _notify();
    }
  }
}

/// 테스트·미리보기용 메모리 구현
class InMemoryDiagnosticLogRepository extends _BaseDiagnosticLogRepository {
  InMemoryDiagnosticLogRepository({
    List<String> initial = const [],
    DateTime Function()? now,
  })  : _lines = _cap(_clean(initial)),
        super(now ?? DateTime.now);

  List<String> _lines;

  /// 다른 isolate 가 쓴 것처럼 붙여 둘 줄 ([reload] 때 반영)
  List<String>? pendingExternal;
  int reloadCalls = 0;

  @override
  List<String> lines() => List.unmodifiable(_lines);

  @override
  Future<void> _store(List<String> lines) async => _lines = List.of(lines);

  @override
  Future<void> reload() async {
    reloadCalls++;
    final ext = pendingExternal;
    if (ext == null) return;
    pendingExternal = null;
    _lines = _cap([..._lines, ..._clean(ext)]);
    _notify();
  }
}
