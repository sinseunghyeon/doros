import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/time/zones.dart';
import '../features/onboarding/domain/user_role.dart';
import '../features/schedule/domain/dday_entry.dart';
import '../features/schedule/domain/watch_schedule.dart';
import '../features/watch/domain/ship_settings.dart';

/// 기존 네이티브 `ship_time` prefs 를 한 번 읽는 함수 (Pigeon 래퍼를 주입).
/// 이전할 값이 없거나 읽을 수 없으면 null.
typedef LegacySettingsReader = Future<LegacySettings?> Function();

/// 기존 네이티브 prefs 값. [hasOffset] 가 false 면 [settings] 의 오프셋은 기기 오프셋이다.
final class LegacySettings {
  const LegacySettings({required this.settings, this.hasOffset = true});

  final ShipSettings settings;
  final bool hasOffset;
}

/// 이 기기의 선박 시간 설정 저장소. 구현은 Riverpod 을 모르고,
/// 위젯 백그라운드 isolate 에서도 그대로 만든다 (03-data.md §2).
abstract class SettingsRepository {
  /// 지금 값 전체
  ShipSettings current();

  OffsetMinutes shipOffset();
  Future<void> setShipOffset(OffsetMinutes value);

  int widgetOpacity();
  Future<void> setWidgetOpacity(int value);

  /// crew 에서 "기기 시간대도 함께"
  bool syncDeviceTz();
  Future<void> setSyncDeviceTz(bool value);

  String ddayTitle();

  /// "yyyy-MM-dd" 또는 ''
  String ddayDate();

  /// 기간 일정의 마지막 날 "yyyy-MM-dd". 하루짜리·없으면 '' ([ddayDate] 와 같은 날).
  String ddayEndDate();

  /// [date] 가 비면 디데이 삭제. 형식이 틀리면 [ArgumentError].
  Future<void> setDday(String title, String date);

  bool useRoot();
  Future<void> setUseRoot(bool value);

  // ── 1.5단계 ──

  /// 고른 역할. 처음 설치해서 아직 고르지 않았으면 null (역할 선택 화면).
  /// 1.5단계 전부터 쓰던 기기는 [SharedPreferencesSettingsRepository.open] 이 항해사로 채운다.
  UserRole? role();
  Future<void> setRole(UserRole role);

  /// 일정(디데이) 여러 개. 새 목록을 아직 저장한 적 없으면 기존 단일 디데이
  /// ([ddayTitle]/[ddayDate])를 [DdayEntry.legacyId] 항목 하나로 보여 준다 (이전 호환).
  List<DdayEntry> ddays();

  /// 위젯에 보일 대표 일정 id (없으면 null)
  String? primaryDdayId();

  /// 목록과 대표 일정을 저장한다. 대표 일정은 기존 키(`doros.dday_title`/`doros.dday_date`)에도
  /// 비춰서 위젯 스냅샷·기존 네이티브 prefs 미러·위젯 콜백이 그대로 동작한다.
  /// [primaryId] 가 목록에 없으면 날짜가 가장 이른 일정. 날짜 형식이 틀리면 [ArgumentError].
  Future<void> saveDdays(List<DdayEntry> entries, {String? primaryId});

  /// 반복 당직 스케줄
  List<WatchSchedule> watchSchedules();

  /// 구간이 겹치거나 비면 [ArgumentError]
  Future<void> saveWatchSchedules(List<WatchSchedule> schedules);

  int schemaVersion();

  /// 다른 isolate(위젯 콜백)가 바꾼 값을 다시 읽는다 (앱 복귀 때)
  Future<void> reload();

  /// 값이 바뀔 때마다 (같은 isolate 안의 쓰기·reload 로 달라졌을 때)
  Stream<void> get changes;
}

/// prefs 키 (한곳에 모은다, 03-data.md §8)
abstract final class SettingsKeys {
  static const schemaVersion = 'doros.schema_version';
  static const shipOffsetMinutes = 'doros.ship_offset_minutes';
  static const widgetOpacity = 'doros.widget_opacity';
  static const syncDeviceTz = 'doros.sync_device_tz';
  static const ddayTitle = 'doros.dday_title';
  static const ddayDate = 'doros.dday_date';

  /// 대표 일정이 기간이면 마지막 날 (없으면 '') — 위젯 스냅샷용 미러
  static const ddayEndDate = 'doros.dday_end_date';
  static const useRoot = 'doros.use_root';

  // 1.5단계 (schema 2)
  static const userRole = 'doros.user_role';
  static const ddays = 'doros.ddays';
  static const ddayPrimaryId = 'doros.dday_primary_id';
  static const watchSchedules = 'doros.watch_schedules';

  /// 기존 네이티브 `ship_time` 값을 옮겼음
  static const migratedV1 = 'doros.migrated_v1';
}

/// 현재 스키마 버전
/// 2: 역할·일정 여러 개·반복 당직 (1.5단계)
const int kSettingsSchemaVersion = 2;

String _normDdayTitle(String title) {
  final t = title.trim();
  return t.length > kDdayTitleMaxLength
      ? t.substring(0, kDdayTitleMaxLength)
      : t;
}

/// 공통 검증·정규화. 하위 클래스는 저장만 한다.
abstract class _BaseSettingsRepository implements SettingsRepository {
  final _changes = StreamController<void>.broadcast();

  @override
  Stream<void> get changes => _changes.stream;

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  @override
  ShipSettings current() => ShipSettings(
        shipOffsetMinutes: shipOffset(),
        widgetOpacity: widgetOpacity(),
        syncDeviceTz: syncDeviceTz(),
        ddayTitle: ddayTitle(),
        ddayDate: ddayDate(),
        ddayEndDate: ddayEndDate(),
        useRoot: useRoot(),
      );

  Future<void> _write(String key, Object value);
  Future<void> _writeAll(Map<String, Object> values);

  /// 문자열 값 (없으면 null)
  String? _readString(String key);

  /// reload 전후 비교용 — [current] 에 없는 1.5단계 값까지
  String _extrasFingerprint() => [
        _readString(SettingsKeys.userRole),
        _readString(SettingsKeys.ddays),
        _readString(SettingsKeys.ddayPrimaryId),
        _readString(SettingsKeys.watchSchedules),
      ].join('\u0000');

  @override
  UserRole? role() => UserRole.fromStorage(_readString(SettingsKeys.userRole));

  @override
  Future<void> setRole(UserRole role) async {
    await _write(SettingsKeys.userRole, role.storageKey);
    _notify();
  }

  bool get _hasDdayList => _readString(SettingsKeys.ddays) != null;

  @override
  List<DdayEntry> ddays() {
    if (_hasDdayList) return decodeDdays(_readString(SettingsKeys.ddays));
    final date = ddayDate();
    if (date.isEmpty || !isValidDdayDate(date)) return const [];
    return [DdayEntry(id: DdayEntry.legacyId, title: ddayTitle(), date: date)];
  }

  @override
  String? primaryDdayId() {
    final list = ddays();
    if (list.isEmpty) return null;
    final pinned = _hasDdayList
        ? _readString(SettingsKeys.ddayPrimaryId)
        : DdayEntry.legacyId;
    return resolvePrimaryDday(list, pinnedId: pinned)?.id;
  }

  @override
  Future<void> saveDdays(List<DdayEntry> entries, {String? primaryId}) async {
    final seen = <String>{};
    final clean = <DdayEntry>[];
    for (final e in entries) {
      if (!e.isValid) throw ArgumentError('일정 형식 오류: $e');
      if (!seen.add(e.id)) throw ArgumentError('일정 id 중복: ${e.id}');
      clean.add(e.normalized());
    }
    final primary = resolvePrimaryDday(clean, pinnedId: primaryId);
    await _writeAll({
      SettingsKeys.ddays: encodeDdays(clean),
      SettingsKeys.ddayPrimaryId: primary?.id ?? '',
      // 기존 키 = 대표 일정 (위젯·네이티브 미러·위젯 콜백 호환)
      SettingsKeys.ddayTitle: primary?.widgetTitle ?? '',
      SettingsKeys.ddayDate: primary?.date ?? '',
      SettingsKeys.ddayEndDate:
          primary != null && primary.isPeriod ? primary.end : '',
    });
    _notify();
  }

  @override
  List<WatchSchedule> watchSchedules() =>
      decodeWatchSchedules(_readString(SettingsKeys.watchSchedules));

  @override
  Future<void> saveWatchSchedules(List<WatchSchedule> schedules) async {
    final seen = <String>{};
    final clean = <WatchSchedule>[];
    for (final s in schedules) {
      if (s.id.isEmpty || !seen.add(s.id)) {
        throw ArgumentError('당직 스케줄 id 오류: ${s.id}');
      }
      final blocks = sortBlocks(s.blocks);
      final err = validateWatchBlocks(blocks);
      if (err != null) throw ArgumentError(err);
      clean.add(s.copyWith(
          name: normalizeWatchName(s.name), blocks: List.unmodifiable(blocks)));
    }
    await _write(SettingsKeys.watchSchedules, encodeWatchSchedules(clean));
    _notify();
  }

  @override
  Future<void> setShipOffset(OffsetMinutes value) async {
    await _write(SettingsKeys.shipOffsetMinutes, clampOffset(value));
    _notify();
  }

  @override
  Future<void> setWidgetOpacity(int value) async {
    await _write(SettingsKeys.widgetOpacity, clampOpacity(value));
    _notify();
  }

  @override
  Future<void> setSyncDeviceTz(bool value) async {
    await _write(SettingsKeys.syncDeviceTz, value);
    _notify();
  }

  @override
  Future<void> setDday(String title, String date) async {
    final d = date.trim();
    if (!isValidDdayDate(d)) {
      throw ArgumentError('날짜 형식 오류: $date');
    }
    if (_hasDdayList) {
      // 1.5단계 목록이 있으면 대표 일정을 바꾸거나 지운다 (기존 API 호환)
      final list = ddays();
      final pid = primaryDdayId();
      if (d.isEmpty) {
        await saveDdays([
          for (final e in list)
            if (e.id != pid) e
        ]);
        return;
      }
      final id = pid ?? DdayEntry.legacyId;
      final updated = DdayEntry(
          id: id, kind: DdayKind.other, title: _normDdayTitle(title), date: d);
      await saveDdays([
        for (final e in list)
          if (e.id != id) e,
        updated,
      ], primaryId: id);
      return;
    }
    await _writeAll({
      SettingsKeys.ddayTitle: d.isEmpty ? '' : _normDdayTitle(title),
      SettingsKeys.ddayDate: d,
      SettingsKeys.ddayEndDate: '',
    });
    _notify();
  }

  @override
  Future<void> setUseRoot(bool value) async {
    await _write(SettingsKeys.useRoot, value);
    _notify();
  }

  Future<void> dispose() => _changes.close();
}

/// `shared_preferences` 구현. [open] 이 첫 실행 이전(migration)을 맡는다.
class SharedPreferencesSettingsRepository extends _BaseSettingsRepository {
  SharedPreferencesSettingsRepository._(this._prefs);

  final SharedPreferences _prefs;

  /// prefs 를 열고, 아직 옮기지 않았으면 [legacy] 에서 기존 값을 한 번 옮긴다.
  /// - 이미 Dart 키가 있는 값은 덮어쓰지 않는다.
  /// - [legacy] 읽기가 실패하면 기본값으로 시작하고 표시(migrated_v1)를 남기지 않아 다음에 다시 시도한다.
  static Future<SharedPreferencesSettingsRepository> open({
    SharedPreferences? prefs,
    LegacySettingsReader? legacy,
  }) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    final repo = SharedPreferencesSettingsRepository._(p);
    // 1.5단계 전부터 쓰던 기기인지 (이전에 Dart 설정을 만든 적 있음)
    final existingInstall = p.containsKey(SettingsKeys.schemaVersion);
    final hadLegacy = await repo._migrate(legacy);
    if (!p.containsKey(SettingsKeys.userRole) &&
        (existingInstall || hadLegacy)) {
      // 업데이트한 기존 사용자는 항해사였다 → 역할 선택 화면 없이 그대로
      await p.setString(SettingsKeys.userRole, UserRole.navigator.storageKey);
    }
    return repo;
  }

  /// 기존 네이티브 값을 옮겼으면 true
  Future<bool> _migrate(LegacySettingsReader? legacy) async {
    if (_prefs.getBool(SettingsKeys.migratedV1) == true) {
      await _prefs.setInt(SettingsKeys.schemaVersion, kSettingsSchemaVersion);
      return false;
    }
    LegacySettings? old;
    var readOk = true;
    if (legacy != null) {
      try {
        old = await legacy();
      } catch (_) {
        readOk = false;
      }
    }
    final s = old?.settings;
    Future<void> putIfAbsent(String key, Object value) async {
      if (_prefs.containsKey(key)) return;
      if (value is int) {
        await _prefs.setInt(key, value);
      } else if (value is bool) {
        await _prefs.setBool(key, value);
      } else if (value is String) {
        await _prefs.setString(key, value);
      }
    }

    if (s != null) {
      await putIfAbsent(
          SettingsKeys.shipOffsetMinutes, clampOffset(s.shipOffsetMinutes));
      await putIfAbsent(
          SettingsKeys.widgetOpacity, clampOpacity(s.widgetOpacity));
      await putIfAbsent(SettingsKeys.syncDeviceTz, s.syncDeviceTz);
      if (isValidDdayDate(s.ddayDate) && s.ddayDate.trim().isNotEmpty) {
        await putIfAbsent(SettingsKeys.ddayTitle, _normDdayTitle(s.ddayTitle));
        await putIfAbsent(SettingsKeys.ddayDate, s.ddayDate.trim());
      }
      await putIfAbsent(SettingsKeys.useRoot, s.useRoot);
    }
    await _prefs.setInt(SettingsKeys.schemaVersion, kSettingsSchemaVersion);
    if (readOk) await _prefs.setBool(SettingsKeys.migratedV1, true);
    return s != null && old!.hasOffset;
  }

  /// 기존 값을 옮겼는지 (테스트·진단용)
  bool get migrated => _prefs.getBool(SettingsKeys.migratedV1) == true;

  @override
  OffsetMinutes shipOffset() =>
      clampOffset(_prefs.getInt(SettingsKeys.shipOffsetMinutes) ??
          ShipSettings.defaultOffsetMinutes);

  @override
  int widgetOpacity() =>
      clampOpacity(_prefs.getInt(SettingsKeys.widgetOpacity) ??
          ShipSettings.defaultWidgetOpacity);

  @override
  bool syncDeviceTz() => _prefs.getBool(SettingsKeys.syncDeviceTz) ?? true;

  @override
  String ddayTitle() => _prefs.getString(SettingsKeys.ddayTitle) ?? '';

  @override
  String ddayDate() => _prefs.getString(SettingsKeys.ddayDate) ?? '';

  @override
  String ddayEndDate() => _prefs.getString(SettingsKeys.ddayEndDate) ?? '';

  @override
  bool useRoot() => _prefs.getBool(SettingsKeys.useRoot) ?? false;

  @override
  int schemaVersion() =>
      _prefs.getInt(SettingsKeys.schemaVersion) ?? kSettingsSchemaVersion;

  @override
  Future<void> reload() async {
    final before = current();
    final beforeExtras = _extrasFingerprint();
    await _prefs.reload();
    if (current() != before || _extrasFingerprint() != beforeExtras) _notify();
  }

  @override
  String? _readString(String key) => _prefs.getString(key);

  @override
  Future<void> _write(String key, Object value) => _writeAll({key: value});

  @override
  Future<void> _writeAll(Map<String, Object> values) async {
    for (final e in values.entries) {
      final v = e.value;
      final ok = switch (v) {
        int() => await _prefs.setInt(e.key, v),
        bool() => await _prefs.setBool(e.key, v),
        String() => await _prefs.setString(e.key, v),
        _ => throw ArgumentError('지원하지 않는 값: $v'),
      };
      if (!ok) throw StateError('설정 저장 실패: ${e.key}');
    }
  }
}

/// 테스트·미리보기용 메모리 구현
class InMemorySettingsRepository extends _BaseSettingsRepository {
  /// [role] 기본값은 항해사 (테스트·미리보기에서 역할 선택 화면을 건너뛴다).
  /// 첫 실행 흐름을 보려면 두 번째 인자로 null 을 넘긴다.
  InMemorySettingsRepository([
    ShipSettings initial = const ShipSettings(),
    UserRole? role = UserRole.navigator,
  ]) : _values = {
          if (role != null) SettingsKeys.userRole: role.storageKey,
          SettingsKeys.shipOffsetMinutes:
              clampOffset(initial.shipOffsetMinutes),
          SettingsKeys.widgetOpacity: clampOpacity(initial.widgetOpacity),
          SettingsKeys.syncDeviceTz: initial.syncDeviceTz,
          SettingsKeys.ddayTitle: initial.ddayTitle,
          SettingsKeys.ddayDate: initial.ddayDate,
          SettingsKeys.ddayEndDate: initial.ddayEndDate,
          SettingsKeys.useRoot: initial.useRoot,
          SettingsKeys.schemaVersion: kSettingsSchemaVersion,
        };

  final Map<String, Object> _values;

  /// 다른 isolate 가 바꾼 것처럼 값을 바꿔 둔다 ([reload] 때 반영된 것으로 본다)
  ShipSettings? pendingExternal;
  int reloadCalls = 0;

  /// 다음 쓰기에서 던질 예외 (한 번만)
  Object? failNextWrite;

  @override
  OffsetMinutes shipOffset() => _values[SettingsKeys.shipOffsetMinutes]! as int;

  @override
  int widgetOpacity() => _values[SettingsKeys.widgetOpacity]! as int;

  @override
  bool syncDeviceTz() => _values[SettingsKeys.syncDeviceTz]! as bool;

  @override
  String ddayTitle() => _values[SettingsKeys.ddayTitle]! as String;

  @override
  String ddayDate() => _values[SettingsKeys.ddayDate]! as String;

  @override
  String ddayEndDate() => (_values[SettingsKeys.ddayEndDate] as String?) ?? '';

  @override
  bool useRoot() => _values[SettingsKeys.useRoot]! as bool;

  @override
  int schemaVersion() => _values[SettingsKeys.schemaVersion]! as int;

  @override
  String? _readString(String key) {
    final v = _values[key];
    return v is String ? v : null;
  }

  /// 다른 isolate 가 바꾼 1.5단계 값 (reload 때 반영)
  Map<String, String>? pendingExternalExtras;

  @override
  Future<void> reload() async {
    reloadCalls++;
    final extras = pendingExternalExtras;
    if (extras != null) {
      pendingExternalExtras = null;
      _values.addAll(extras);
      _notify();
    }
    final ext = pendingExternal;
    if (ext == null) return;
    pendingExternal = null;
    _values
      ..[SettingsKeys.shipOffsetMinutes] = clampOffset(ext.shipOffsetMinutes)
      ..[SettingsKeys.widgetOpacity] = clampOpacity(ext.widgetOpacity)
      ..[SettingsKeys.syncDeviceTz] = ext.syncDeviceTz
      ..[SettingsKeys.ddayTitle] = ext.ddayTitle
      ..[SettingsKeys.ddayDate] = ext.ddayDate
      ..[SettingsKeys.ddayEndDate] = ext.ddayEndDate
      ..[SettingsKeys.useRoot] = ext.useRoot;
    _notify();
  }

  @override
  Future<void> _write(String key, Object value) => _writeAll({key: value});

  @override
  Future<void> _writeAll(Map<String, Object> values) async {
    final e = failNextWrite;
    if (e != null) {
      failNextWrite = null;
      throw e;
    }
    _values.addAll(values);
  }
}
