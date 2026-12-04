import 'dart:async';

import '../../../core/ship/ship_snapshot.dart';
import '../../../core/time/zones.dart';
import '../../../core/widget/widget_snapshot.dart';
import '../../../data/diagnostic_log_repository.dart';
import '../../../data/settings_repository.dart';
import '../../../platform/device_platform.dart';
import '../../../platform/ship_bridge.dart';
import '../../../platform/widget_bridge.dart';
import '../../schedule/domain/dday_entry.dart';
import '../../schedule/domain/watch_schedule.dart';
import '../domain/ship_settings.dart';

/// 동작 하나의 결과. [message] 가 있으면 화면이 토스트로 보인다.
final class ShipActionResult {
  const ShipActionResult({
    required this.ok,
    this.message,
    this.status = ShipApplyStatus.none,
    this.statusText = '',
    this.apply,
  });

  final bool ok;
  final String? message;

  /// 기기 시간대 적용 상태 (적용하지 않은 동작은 none)
  final ShipApplyStatus status;
  final String statusText;

  /// crew 에서 실제로 apply 를 불렀을 때만
  final ApplyResult? apply;

  static const quiet = ShipActionResult(ok: true);
}

/// 선박 시간 변경의 단일 진입점 (Dart). 앱 ViewModel 과 위젯 백그라운드 콜백이 같이 쓴다.
/// Riverpod 을 모르고, 순서는 언제나:
///   1. 계산(clampOffset·systemZoneId) → 2. [SettingsRepository] 저장 → 3. 기존 네이티브 prefs 미러
///   → 4. 위젯 스냅샷 → 5. crew 이고 sync 면 `DevicePlatform.control.apply(zoneId)` → 6. 결과로 위젯 다시
/// Kotlin 은 apply(zoneId) 와 검증만 한다 (M4).
class ShipTimeService {
  ShipTimeService({
    required this.settings,
    required this.widgets,
    required this.platform,
    this.bridge,
    this.log,
    int Function()? nowMs,
    this.applyBudget = const Duration(seconds: 15),
  }) : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  final SettingsRepository settings;
  final WidgetBridge widgets;
  final DevicePlatform platform;
  final ShipBridge? bridge;

  /// Dart 진단 로그 (M5). null 이면 남기지 않는다
  final DiagnosticLogRepository? log;
  final Duration applyBudget;
  final int Function() _nowMs;

  Future<void> _tail = Future.value();

  /// 같은 서비스로 들어온 동작은 하나씩 (빠른 연타가 서로의 오프셋을 덮지 않도록)
  Future<T> _serial<T>(Future<T> Function() op) {
    final next = _tail.then((_) => op());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  bool get _hasControl =>
      platform.capabilities.deviceTzControl && platform.control != null;

  /// 지금 설정으로 만든 위젯 스냅샷
  WidgetSnapshot snapshot({WidgetApplyHint hint = WidgetApplyHint.none}) {
    final s = settings.current();
    return buildWidgetSnapshot(
      shipOffset: s.shipOffsetMinutes,
      widgetOpacity: s.widgetOpacity,
      deviceTzControl: _hasControl,
      syncDeviceTz: s.syncDeviceTz,
      ddayTitle: s.ddayTitle,
      ddayDate: s.ddayDate,
      ddayEndDate: s.ddayEndDate,
      nowMs: _nowMs(),
      hint: hint,
    );
  }

  /// 위젯에 지금 값을 쓴다. 실패해도 동작은 계속한다 (false 반환).
  Future<bool> pushWidget({WidgetApplyHint hint = WidgetApplyHint.none}) async {
    try {
      await widgets.push(snapshot(hint: hint));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 기존 네이티브 prefs 에 비춰 둔다 (실패해도 계속)
  Future<void> _mirror() async {
    final b = bridge;
    if (b == null) return;
    try {
      await b.mirrorLegacy(settings.current());
    } catch (_) {}
  }

  Future<void> _log(List<String> lines) async {
    final l = log;
    if (l == null || lines.isEmpty) return;
    try {
      await l.append(lines);
    } catch (_) {}
  }

  /// ±60 / ±30 분 (위젯 버튼·시간 탭 버튼)
  Future<ShipActionResult> adjust(int deltaMinutes, {Duration? budget}) =>
      _serial(() async {
        final o = adjustedOffset(settings.shipOffset(), deltaMinutes);
        await settings.setShipOffset(o);
        return _applyCurrent(budget);
      });

  /// 분 단위 오프셋 지정
  Future<ShipActionResult> setOffset(int offsetMinutes, {Duration? budget}) =>
      _serial(() async {
        await settings.setShipOffset(clampOffset(offsetMinutes));
        return _applyCurrent(budget);
      });

  /// 지금 오프셋을 다시 적용
  Future<ShipActionResult> reapply({Duration? budget}) =>
      _serial(() => _applyCurrent(budget));

  /// 기기 오프셋을 선박 시간으로 (적용하지 않음 — 기존 동작)
  Future<ShipActionResult> adoptOffset(int deviceOffsetMinutes) =>
      _serial(() async {
        await settings.setShipOffset(clampOffset(deviceOffsetMinutes));
        await _mirror();
        await pushWidget();
        return ShipActionResult.quiet;
      });

  Future<ShipActionResult> setSync(bool enabled) => _serial(() async {
        await settings.setSyncDeviceTz(enabled);
        await _mirror();
        await pushWidget();
        return ShipActionResult.quiet;
      });

  /// [date] 가 비면 삭제. 형식이 틀리면 [ArgumentError]
  Future<ShipActionResult> setDday(String title, String date) =>
      _serial(() async {
        await settings.setDday(title, date);
        await _mirror();
        await pushWidget();
        return ShipActionResult.quiet;
      });

  /// 일정 여러 개 저장 (1.5단계). 대표 일정은 기존 디데이 키에 비춰서 위젯·네이티브 미러에 그대로 간다.
  /// [primaryId] 가 없거나 목록에 없으면 선박 시간 기준 가장 가까운 다가오는 일정.
  Future<ShipActionResult> saveDdays(List<DdayEntry> entries,
          {String? primaryId}) =>
      _serial(() async {
        final s = settings.current();
        final primary = resolvePrimaryDday(entries,
            pinnedId: primaryId,
            nowMs: _nowMs(),
            shipOffsetMinutes: s.shipOffsetMinutes);
        await settings.saveDdays(entries, primaryId: primary?.id);
        await _mirror();
        await pushWidget();
        return ShipActionResult.quiet;
      });

  /// 반복 당직 저장 (위젯에는 아직 보이지 않는다 — 3단계 상태 공유·Live Activity 에서 씀)
  Future<ShipActionResult> saveWatchSchedules(List<WatchSchedule> schedules) =>
      _serial(() async {
        await settings.saveWatchSchedules(schedules);
        return ShipActionResult.quiet;
      });

  Future<ShipActionResult> setWidgetOpacity(int percent) => _serial(() async {
        await settings.setWidgetOpacity(clampOpacity(percent));
        await _mirror();
        await pushWidget();
        return ShipActionResult.quiet;
      });

  Future<ShipActionResult> _applyCurrent(Duration? budget) async {
    final s = settings.current();
    final o = s.shipOffsetMinutes;
    await _mirror();
    final plan = planApply(
      offsetMinutes: o,
      syncDeviceTz: s.syncDeviceTz,
      deviceTzControl: _hasControl,
    );
    switch (plan) {
      case DisplayOnly(:final reason):
        if (reason == DisplayOnlyReason.noSystemZone) {
          await _log(['${offsetLabel(o)}: 해당하는 시스템 시간대가 없어 표시만 함']);
        }
        await pushWidget();
        return ShipActionResult(
          ok: true,
          message: displayOnlyMessage(o, reason),
          statusText: reason == DisplayOnlyReason.noSystemZone
              ? '표시 전용 (시스템 시간대 없음)'
              : '표시 전용',
        );
      case ApplyZone(:final zoneId):
        await pushWidget(hint: WidgetApplyHint.pending);
        final ApplyResult r;
        try {
          r = await platform.control!
              .apply(zoneId, budget: budget ?? applyBudget);
        } catch (e) {
          await pushWidget(hint: WidgetApplyHint.failed);
          return ShipActionResult(
            ok: false,
            message: '적용 실패: $e',
            status: ShipApplyStatus.fail,
            statusText: '적용 실패',
          );
        }
        final status = r.ok
            ? ShipApplyStatus.ok
            : (r.waiting ? ShipApplyStatus.waiting : ShipApplyStatus.fail);
        await pushWidget(
          hint: switch (status) {
            ShipApplyStatus.waiting => WidgetApplyHint.waiting,
            ShipApplyStatus.fail => WidgetApplyHint.failed,
            _ => WidgetApplyHint.none,
          },
        );
        return ShipActionResult(
          ok: r.ok,
          message: r.message,
          status: status,
          statusText: r.message,
          apply: r,
        );
    }
  }
}
