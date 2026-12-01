import 'dart:convert';

/// 반복 당직 스케줄 (스펙 Round 6 `schedule-duty`). 모든 시각은 **선박 시간** 기준 하루(0~1440분) 안의 구간이고,
/// 매일 같은 구간이 반복된다. 스케줄 원본은 이 기기에만 둔다 (그룹에는 3단계에서 파생 상태만 올린다).
/// 순수 Dart — Flutter·Riverpod 을 쓰지 않는다.

const int kMinutesPerDay = 24 * 60;
const int _msPerMinute = 60000;
const int _msPerDay = kMinutesPerDay * _msPerMinute;

/// 프리셋 (스펙: 4시간 교대 / 주간 당직 / 직접)
enum WatchPreset {
  /// 4시간 근무 · 8시간 휴식, 하루 두 번 (선교 당직 표준: 00–04·12–16 / 04–08·16–20 / 08–12·20–24)
  fourOnEightOff('four_on_eight_off', '4시간 교대'),

  /// 6시간 근무 · 6시간 휴식, 하루 두 번
  sixOnSixOff('six_on_six_off', '6시간 교대'),

  /// 주간 당직 (08–12 · 13–17)
  dayWork('day_work', '주간 당직'),

  /// 직접 만든 구간
  custom('custom', '직접 나누기');

  const WatchPreset(this.storageKey, this.label);
  final String storageKey;
  final String label;

  static WatchPreset fromStorage(Object? key) {
    for (final p in values) {
      if (p.storageKey == key) return p;
    }
    return WatchPreset.custom;
  }
}

/// 하루 안의 당직 구간 하나. [startMinute] 0~1439, [durationMinutes] 1~1440.
/// 자정을 넘는 구간(예: 20:00부터 6시간)도 된다.
final class WatchBlock {
  const WatchBlock({required this.startMinute, required this.durationMinutes});

  final int startMinute;
  final int durationMinutes;

  /// 끝 시각 (하루 안으로 접은 값, 0~1439). 24시간 구간이면 시작과 같다.
  int get endMinute => (startMinute + durationMinutes) % kMinutesPerDay;

  bool get isValid =>
      startMinute >= 0 &&
      startMinute < kMinutesPerDay &&
      durationMinutes > 0 &&
      durationMinutes <= kMinutesPerDay;

  /// "08:00–12:00"
  String get rangeText =>
      '${hhmm(startMinute)}–${hhmm(endMinute == 0 && durationMinutes > 0 ? kMinutesPerDay : endMinute)}';

  Map<String, Object> toJson() =>
      {'start': startMinute, 'duration': durationMinutes};

  static WatchBlock? fromJson(Object? json) {
    if (json is! Map) return null;
    final s = json['start'];
    final d = json['duration'];
    if (s is! int || d is! int) return null;
    final b = WatchBlock(startMinute: s, durationMinutes: d);
    return b.isValid ? b : null;
  }

  @override
  bool operator ==(Object other) =>
      other is WatchBlock &&
      other.startMinute == startMinute &&
      other.durationMinutes == durationMinutes;

  @override
  int get hashCode => Object.hash(startMinute, durationMinutes);

  @override
  String toString() => 'WatchBlock($rangeText)';
}

/// "HH:MM" (1440 은 "24:00")
String hhmm(int minuteOfDay) {
  if (minuteOfDay == kMinutesPerDay) return '24:00';
  final m = minuteOfDay % kMinutesPerDay;
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

/// 반복 당직 스케줄 하나
final class WatchSchedule {
  const WatchSchedule({
    required this.id,
    required this.name,
    required this.blocks,
    this.preset = WatchPreset.custom,
    this.enabled = true,
  });

  /// 4시간 교대. [startHour] 는 0·4·8 (첫 구간 시작). 하루 두 번, 12시간 간격.
  factory WatchSchedule.fourOnEightOff({
    required String id,
    int startHour = 0,
    String? name,
    bool enabled = true,
  }) {
    final h = (startHour % 12 ~/ 4) * 4;
    return WatchSchedule(
      id: id,
      name: name ?? '4시간 교대 ${hhmm(h * 60)}',
      preset: WatchPreset.fourOnEightOff,
      enabled: enabled,
      blocks: [
        WatchBlock(startMinute: h * 60, durationMinutes: 240),
        WatchBlock(startMinute: (h + 12) * 60, durationMinutes: 240),
      ],
    );
  }

  /// 6시간 교대. [startHour] 0~5 (첫 구간 시작). 하루 두 번.
  factory WatchSchedule.sixOnSixOff({
    required String id,
    int startHour = 0,
    String? name,
    bool enabled = true,
  }) {
    final h = startHour % 12 >= 6 ? startHour % 12 - 6 : startHour % 12;
    return WatchSchedule(
      id: id,
      name: name ?? '6시간 교대 ${hhmm(h * 60)}',
      preset: WatchPreset.sixOnSixOff,
      enabled: enabled,
      blocks: [
        WatchBlock(startMinute: h * 60, durationMinutes: 360),
        WatchBlock(startMinute: (h + 12) * 60, durationMinutes: 360),
      ],
    );
  }

  /// 주간 당직 08:00–12:00 · 13:00–17:00
  factory WatchSchedule.dayWork({
    required String id,
    String name = '주간 당직',
    bool enabled = true,
  }) =>
      WatchSchedule(
        id: id,
        name: name,
        preset: WatchPreset.dayWork,
        enabled: enabled,
        blocks: const [
          WatchBlock(startMinute: 8 * 60, durationMinutes: 240),
          WatchBlock(startMinute: 13 * 60, durationMinutes: 240),
        ],
      );

  /// 이름 최대 길이
  static const nameMaxLength = 20;

  final String id;
  final String name;
  final WatchPreset preset;

  /// 시작 시각 순, 서로 겹치지 않는다 ([validateWatchBlocks])
  final List<WatchBlock> blocks;
  final bool enabled;

  /// 하루 당직 시간 합 (분)
  int get totalMinutesPerDay =>
      blocks.fold(0, (sum, b) => sum + b.durationMinutes);

  WatchSchedule copyWith({
    String? id,
    String? name,
    WatchPreset? preset,
    List<WatchBlock>? blocks,
    bool? enabled,
  }) =>
      WatchSchedule(
        id: id ?? this.id,
        name: name ?? this.name,
        preset: preset ?? this.preset,
        blocks: blocks ?? this.blocks,
        enabled: enabled ?? this.enabled,
      );

  Map<String, Object> toJson() => {
        'id': id,
        'name': name,
        'preset': preset.storageKey,
        'enabled': enabled,
        'blocks': [for (final b in blocks) b.toJson()],
      };

  static WatchSchedule? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    final rawBlocks = json['blocks'];
    if (id is! String || id.isEmpty || rawBlocks is! List) return null;
    final blocks = <WatchBlock>[];
    for (final b in rawBlocks) {
      final wb = WatchBlock.fromJson(b);
      if (wb == null) return null;
      blocks.add(wb);
    }
    final sorted = sortBlocks(blocks);
    if (validateWatchBlocks(sorted) != null) return null;
    final enabled = json['enabled'];
    return WatchSchedule(
      id: id,
      name: name is String ? normalizeWatchName(name) : '',
      preset: WatchPreset.fromStorage(json['preset']),
      blocks: List.unmodifiable(sorted),
      enabled: enabled is bool ? enabled : true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WatchSchedule &&
      other.id == id &&
      other.name == name &&
      other.preset == preset &&
      other.enabled == enabled &&
      _listEq(other.blocks, blocks);

  @override
  int get hashCode =>
      Object.hash(id, name, preset, enabled, Object.hashAll(blocks));

  @override
  String toString() =>
      'WatchSchedule($id, "$name", ${preset.storageKey}, enabled=$enabled, $blocks)';
}

bool _listEq<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

String normalizeWatchName(String name) {
  final t = name.trim();
  return t.length > WatchSchedule.nameMaxLength
      ? t.substring(0, WatchSchedule.nameMaxLength)
      : t;
}

List<WatchBlock> sortBlocks(Iterable<WatchBlock> blocks) =>
    blocks.toList()..sort((a, b) => a.startMinute.compareTo(b.startMinute));

/// 구간 목록 검사. 문제가 없으면 null, 있으면 사용자에게 보일 문장.
/// - 하나 이상, 각 구간 1분~24시간
/// - 하루(원형) 안에서 서로 겹치지 않음 (자정을 넘는 구간 포함)
String? validateWatchBlocks(List<WatchBlock> blocks) {
  if (blocks.isEmpty) return '당직 구간을 하나 이상 넣어 주세요';
  for (final b in blocks) {
    if (!b.isValid) return '구간 시간이 올바르지 않아요';
  }
  final total = blocks.fold<int>(0, (s, b) => s + b.durationMinutes);
  if (total > kMinutesPerDay) return '당직 시간이 하루(24시간)를 넘어요';
  final sorted = sortBlocks(blocks);
  for (var i = 0; i < sorted.length; i++) {
    final a = sorted[i];
    final next = sorted[(i + 1) % sorted.length];
    if (sorted.length == 1) break;
    // 다음 구간 시작까지의 원형 거리
    var gap = next.startMinute - a.startMinute;
    if (gap <= 0) gap += kMinutesPerDay;
    if (a.durationMinutes > gap) {
      return '${a.rangeText} 구간이 ${next.rangeText} 구간과 겹쳐요';
    }
  }
  return null;
}

/// 한 시점의 당직 상태 (선박 시간 기준 계산, 결과 시각은 UTC epoch ms)
final class WatchState {
  const WatchState._({
    required this.onWatch,
    this.schedule,
    this.currentStartMs,
    this.currentEndMs,
    this.nextStartMs,
    this.nextEndMs,
    this.nextSchedule,
  });

  /// 켜진 스케줄이 없음
  static const none = WatchState._(onWatch: false);

  final bool onWatch;

  /// 지금 당직이면 그 스케줄
  final WatchSchedule? schedule;
  final int? currentStartMs;

  /// 지금 당직이 끝나는 시각 (이어지는 구간은 합쳐서 본다)
  final int? currentEndMs;

  /// 다음 당직 시작·끝 (지금 당직이 아닌 구간 중 가장 가까운 것)
  final int? nextStartMs;
  final int? nextEndMs;
  final WatchSchedule? nextSchedule;

  bool get hasAny => onWatch || nextStartMs != null;
}

/// 한 구간이 실제로 놓이는 시각 (UTC epoch ms)
typedef _Occ = ({int startMs, int endMs, WatchSchedule schedule});

Iterable<_Occ> _occurrences(
    List<WatchSchedule> schedules, int dayStartShipMs, int offsetMs) sync* {
  for (final s in schedules) {
    if (!s.enabled) continue;
    for (var d = -1; d <= 2; d++) {
      for (final b in s.blocks) {
        final startShip =
            dayStartShipMs + d * _msPerDay + b.startMinute * _msPerMinute;
        final start = startShip - offsetMs;
        yield (
          startMs: start,
          endMs: start + b.durationMinutes * _msPerMinute,
          schedule: s,
        );
      }
    }
  }
}

int _floorDiv(int a, int b) {
  final q = a ~/ b;
  final r = a.remainder(b);
  return (r != 0 && (a < 0) != (b < 0)) ? q - 1 : q;
}

/// [nowMs] 시점의 당직 상태. 꺼진 스케줄은 무시한다.
/// 구간은 선박 시간 [shipOffsetMinutes] 의 하루에 놓인다 (선박 시간을 바꾸면 당직도 그 시각을 따라간다).
WatchState watchStateAt(
  List<WatchSchedule> schedules, {
  required int nowMs,
  required int shipOffsetMinutes,
}) {
  final offsetMs = shipOffsetMinutes * _msPerMinute;
  final dayStartShip = _floorDiv(nowMs + offsetMs, _msPerDay) * _msPerDay;
  final occ = _occurrences(schedules, dayStartShip, offsetMs).toList()
    ..sort((a, b) => a.startMs.compareTo(b.startMs));
  if (occ.isEmpty) return WatchState.none;

  _Occ? current;
  for (final o in occ) {
    if (o.startMs <= nowMs && nowMs < o.endMs) {
      if (current == null || o.endMs > current.endMs) current = o;
    }
  }
  if (current != null) {
    // 끝나자마자 이어지는 구간(같은·다른 스케줄)은 하나의 당직으로 합친다
    var end = current.endMs;
    var extended = true;
    while (extended) {
      extended = false;
      for (final o in occ) {
        if (o.startMs <= end && o.endMs > end) {
          end = o.endMs;
          extended = true;
        }
      }
    }
    _Occ? next;
    for (final o in occ) {
      if (o.startMs > end) {
        next = o;
        break;
      }
    }
    return WatchState._(
      onWatch: true,
      schedule: current.schedule,
      currentStartMs: current.startMs,
      currentEndMs: end,
      nextStartMs: next?.startMs,
      nextEndMs: next?.endMs,
      nextSchedule: next?.schedule,
    );
  }
  for (final o in occ) {
    if (o.startMs > nowMs) {
      return WatchState._(
        onWatch: false,
        nextStartMs: o.startMs,
        nextEndMs: o.endMs,
        nextSchedule: o.schedule,
      );
    }
  }
  return WatchState.none;
}

/// 다음 당직 시작 시각 (UTC epoch ms). 켜진 스케줄이 없으면 null.
int? nextWatchStartMs(
  List<WatchSchedule> schedules, {
  required int nowMs,
  required int shipOffsetMinutes,
}) =>
    watchStateAt(schedules, nowMs: nowMs, shipOffsetMinutes: shipOffsetMinutes)
        .nextStartMs;

/// 스케줄에서 파생한 내 상태 문장 (스펙: 직접 지정 > 스케줄 파생 > 없음. 직접 지정은 3단계)
/// 예: "당직 중 · 12:00까지", "휴식 · 16:00 당직". 시각은 선박 시간.
String? derivedStatusText(WatchState s, {required int shipOffsetMinutes}) {
  String at(int ms) {
    final m = _floorDiv(ms + shipOffsetMinutes * _msPerMinute, _msPerMinute) %
        kMinutesPerDay;
    return hhmm(m);
  }

  if (s.onWatch && s.currentEndMs != null) {
    return '당직 중 · ${at(s.currentEndMs!)}까지';
  }
  if (s.nextStartMs != null) return '휴식 · ${at(s.nextStartMs!)} 당직';
  return null;
}

/// 저장 형식 (JSON 배열)
String encodeWatchSchedules(List<WatchSchedule> list) =>
    jsonEncode([for (final s in list) s.toJson()]);

List<WatchSchedule> decodeWatchSchedules(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return const [];
  }
  if (decoded is! List) return const [];
  final seen = <String>{};
  final out = <WatchSchedule>[];
  for (final j in decoded) {
    final s = WatchSchedule.fromJson(j);
    if (s != null && seen.add(s.id)) out.add(s);
  }
  return List.unmodifiable(out);
}

/// 겹치지 않는 새 id
String newWatchId(int nowMs, Iterable<WatchSchedule> existing) {
  final ids = existing.map((e) => e.id).toSet();
  final base = 'w${nowMs.toRadixString(36)}';
  var id = base;
  var n = 1;
  while (ids.contains(id)) {
    id = '$base-${n++}';
  }
  return id;
}
