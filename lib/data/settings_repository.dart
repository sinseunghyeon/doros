import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/time/zones.dart';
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

  /// [date] 가 비면 디데이 삭제. 형식이 틀리면 [ArgumentError].
  Future<void> setDday(String title, String date);

  bool useRoot();
  Future<void> setUseRoot(bool value);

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
  static const useRoot = 'doros.use_root';

  /// 기존 네이티브 `ship_time` 값을 옮겼음
  static const migratedV1 = 'doros.migrated_v1';
}

/// 현재 스키마 버전
const int kSettingsSchemaVersion = 1;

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
        useRoot: useRoot(),
      );

  Future<void> _write(String key, Object value);
  Future<void> _writeAll(Map<String, Object> values);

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
    await _writeAll({
      SettingsKeys.ddayTitle: d.isEmpty ? '' : _normDdayTitle(title),
      SettingsKeys.ddayDate: d,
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
    await repo._migrate(legacy);
    return repo;
  }

  Future<void> _migrate(LegacySettingsReader? legacy) async {
    if (_prefs.getBool(SettingsKeys.migratedV1) == true) return;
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
  bool useRoot() => _prefs.getBool(SettingsKeys.useRoot) ?? false;

  @override
  int schemaVersion() =>
      _prefs.getInt(SettingsKeys.schemaVersion) ?? kSettingsSchemaVersion;

  @override
  Future<void> reload() async {
    final before = current();
    await _prefs.reload();
    if (current() != before) _notify();
  }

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
  InMemorySettingsRepository([ShipSettings initial = const ShipSettings()])
      : _values = {
          SettingsKeys.shipOffsetMinutes:
              clampOffset(initial.shipOffsetMinutes),
          SettingsKeys.widgetOpacity: clampOpacity(initial.widgetOpacity),
          SettingsKeys.syncDeviceTz: initial.syncDeviceTz,
          SettingsKeys.ddayTitle: initial.ddayTitle,
          SettingsKeys.ddayDate: initial.ddayDate,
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
  bool useRoot() => _values[SettingsKeys.useRoot]! as bool;

  @override
  int schemaVersion() => _values[SettingsKeys.schemaVersion]! as int;

  @override
  Future<void> reload() async {
    reloadCalls++;
    final ext = pendingExternal;
    if (ext == null) return;
    pendingExternal = null;
    _values
      ..[SettingsKeys.shipOffsetMinutes] = clampOffset(ext.shipOffsetMinutes)
      ..[SettingsKeys.widgetOpacity] = clampOpacity(ext.widgetOpacity)
      ..[SettingsKeys.syncDeviceTz] = ext.syncDeviceTz
      ..[SettingsKeys.ddayTitle] = ext.ddayTitle
      ..[SettingsKeys.ddayDate] = ext.ddayDate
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
