import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/doros_theme.dart';
import '../../../core/time/dst_free_cities.dart' show allSupportedOffsets;
import '../../../core/time/zones.dart';
import '../../../core/ui/doros_widgets.dart';
import '../../../ui.dart';
import '../../location/presentation/location_zone_sheet.dart';

/// 시간대 고르기 결과
final class ZonePick {
  const ZonePick(this.offsetMinutes, {this.appliedByLocation = false});

  /// 고른 오프셋 (분)
  final int offsetMinutes;

  /// 위치 추천 시트에서 「적용」으로 이미 선박 시간을 바꿨음 (다시 적용하지 말고 확인 시트만)
  final bool appliedByLocation;
}

/// 선박 시간대 고르기 (목업 `zone-picker` / `zone-picker-loc`, 전체 화면).
Future<ZonePick?> showZonePicker(BuildContext context,
        {required int current}) =>
    Navigator.of(context, rootNavigator: true).push<ZonePick>(MaterialPageRoute(
      builder: (_) => ZonePickerScreen(current: current),
      settings: const RouteSettings(name: '/zone-picker'),
    ));

/// 기기 시계까지 바꿀 수 있는(실제로 쓰이는) 시간대인지
bool _real(int o) => o % 60 == 0 || kHalfHourZones.containsKey(o);

/// "+9h" / "+9h 30m" / "−3h" (h·m 은 작게)
List<(String, bool)> _offParts(int o) {
  final a = o.abs();
  final sign = o > 0 ? '+' : (o < 0 ? '−' : '');
  return [
    ('$sign${a ~/ 60}', false),
    ('h', true),
    if (a % 60 != 0) ...[(' ${a % 60}', false), ('m', true)],
  ];
}

String _relative(int o) {
  if (o == 0) return 'UTC와 같음';
  final a = o.abs();
  final t = a % 60 == 0 ? '${a ~/ 60}시간' : '${a ~/ 60}시간 ${a % 60}분';
  return 'UTC보다 $t ${o > 0 ? '빠름' : '느림'}';
}

String _cities(int o) {
  final c = dstFreeCityFor(o);
  if (c == null) return '쓰는 도시 없음';
  return [c.nameKo, if (c.alsoKo.isNotEmpty) c.alsoKo.first].join(', ');
}

class ZonePickerScreen extends ConsumerStatefulWidget {
  const ZonePickerScreen({super.key, required this.current});
  final int current;

  @override
  ConsumerState<ZonePickerScreen> createState() => _ZonePickerScreenState();
}

class _ZonePickerScreenState extends ConsumerState<ZonePickerScreen> {
  final _query = TextEditingController();
  late final List<int> _all = allSupportedOffsets();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool _matches(int o, String q) {
    final t = q.trim().replaceAll('−', '-').replaceAll(' ', '');
    if (t.isEmpty) return true;
    final num = RegExp(r'^[+-]?\d{1,2}(:\d{0,2})?$');
    if (num.hasMatch(t)) {
      final label = offsetLabel(o).substring(3); // "+9", "+9:30", "-3"
      final want = t.startsWith('+') || t.startsWith('-') ? t : '+$t';
      return label == want ||
          label.startsWith(want.contains(':') ? want : '$want:') ||
          label == want;
    }
    final c = dstFreeCityFor(o);
    if (c == null) return false;
    final hay =
        [c.nameKo, c.nameEn, c.countryKo, ...c.alsoKo].join(' ').toLowerCase();
    return hay.contains(t.toLowerCase());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final nowUtc = DateTime.fromMillisecondsSinceEpoch(
        ref.read(nowMsProvider)(),
        isUtc: true);
    final q = _query.text;
    final List<Widget> rows;
    if (q.trim().isEmpty) {
      final near = [
        for (final o in _all)
          if (o != widget.current &&
              (o - widget.current).abs() <= 120 &&
              _real(o))
            o
      ];
      final rest = [
        for (final o in _all)
          if (o != widget.current && !near.contains(o)) o
      ];
      rows = [
        const _GroupHeader('지금 선택'),
        _zr(widget.current, nowUtc),
        if (near.isNotEmpty) const _GroupHeader('가까운 시간대'),
        for (final o in near) _zr(o, nowUtc),
        // 목업: 가까운 시간대 바로 아래 안내 (다른 시간대는 그 아래로 이어진다)
        _note(c),
        const _GroupHeader('다른 시간대'),
        for (final o in rest) _zr(o, nowUtc),
      ];
    } else {
      final hits = [
        for (final o in _all)
          if (_matches(o, q)) o
      ];
      rows = [
        const _GroupHeader('검색 결과'),
        if (hits.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: Text('맞는 시간대가 없어요',
                style: DorosType.body.copyWith(color: c.text3)),
          ),
        for (final o in hits) _zr(o, nowUtc),
      ];
    }
    return Scaffold(
      backgroundColor: c.bg,
      appBar: const DorosAppBar(title: '선박 시간대', height: 64),
      body: ListView(
        key: const ValueKey('zone-list'),
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        children: [
          // .search: 4 16 8 · 56 · 모서리 28 · surface-dim · 아이콘 간격 14 · 16px
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
                color: c.surfaceDim, borderRadius: BorderRadius.circular(28)),
            child: Row(children: [
              DorosIcon(DorosIcons.mSearch, color: c.text2),
              const SizedBox(width: 14),
              Expanded(
                child: TextField(
                  key: const ValueKey('zone-search'),
                  controller: _query,
                  onChanged: (_) => setState(() {}),
                  style: DorosType.body.copyWith(fontSize: 16, color: c.text),
                  cursorColor: c.accent,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    hintText: '도시 이름 또는 +9 처럼 입력',
                    hintStyle:
                        DorosType.body.copyWith(fontSize: 16, color: c.text2),
                  ),
                ),
              ),
            ]),
          ),
          if (q.trim().isEmpty) ...[
            _locRow(c),
            // .rule: 1px · 좌우 24
            Container(
                height: 1,
                margin: const EdgeInsets.symmetric(horizontal: 24),
                color: c.line),
          ],
          ...rows,
          if (q.trim().isNotEmpty) _note(c),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  /// .locrow: 최소 64 · 0 24 · 간격 16 · 강조색 — gps 24 · 제목 bodyM · 설명 caption text-3 · chev 20 text-3
  Widget _locRow(DorosColors c) => InkWell(
        key: const ValueKey('zone-location'),
        onTap: () async {
          final o =
              await showLocationZoneFlow(context, ref, current: widget.current);
          if (o != null && mounted) {
            Navigator.pop(context, ZonePick(o, appliedByLocation: true));
          }
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Row(children: [
            DorosIcon(DorosIcons.gps, size: 24, color: c.accent),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('현재 위치로 추천받기',
                        style: DorosType.bodyM.copyWith(color: c.accent)),
                    const SizedBox(height: 2),
                    Text('경도로 해상 시간대를 계산해요 · 자동 적용 안 함',
                        style: DorosType.caption.copyWith(color: c.text3)),
                  ]),
            ),
            const SizedBox(width: 16),
            DorosIcon(DorosIcons.chev, size: 20, color: c.text3),
          ]),
        ),
      );

  Widget _note(DorosColors c) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
        child: Text('30분 단위 시간대는 일부만 기기 시계까지 바뀌어요. 나머지는 앱과 위젯에만 표시돼요.',
            style: DorosType.caption.copyWith(height: 18 / 12, color: c.text3)),
      );

  /// .zr: 최소 64 · 0 24 · 간격 16 · 오프셋 96 (17/600 + 13/500 h·m) · 오른쪽 시각 15 text-2
  Widget _zr(int o, DateTime nowUtc) {
    final c = context.doros;
    final sel = o == widget.current;
    final dim = systemZoneId(o) == null;
    final offColor = sel ? c.accent : c.text;
    return InkWell(
      key: ValueKey('zone-$o'),
      onTap: () => Navigator.pop(context, ZonePick(o)),
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        color: sel ? c.accentSoft : null,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        child: Row(children: [
          SizedBox(
            width: 96,
            child: Text.rich(
              TextSpan(children: [
                for (final (t, small) in _offParts(o))
                  TextSpan(
                      text: t,
                      style: small
                          ? DorosType.label
                              .copyWith(color: sel ? c.accent : c.text2)
                          : null),
              ]),
              style: DorosType.zone.copyWith(color: offColor),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_cities(o), style: DorosType.bodyM.copyWith(color: c.text)),
              const SizedBox(height: 2),
              Text(dim ? '앱과 위젯에만 표시돼요' : _relative(o),
                  style: DorosType.caption
                      .copyWith(color: dim ? c.warn : c.text3)),
            ]),
          ),
          const SizedBox(width: 16),
          if (sel)
            DorosIcon(DorosIcons.check, size: 22, color: c.text)
          else
            Text(fmtTime(nowUtc.add(Duration(minutes: o)), sec: false),
                style: DorosType.body
                    .copyWith(color: c.text2, fontFeatures: DorosType.tnum)),
        ]),
      ),
    );
  }
}

/// .gh: 20 24 6, 13/500 text-2
class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 6),
        child: Text(text,
            style: DorosType.label
                .copyWith(height: 16 / 13, color: context.doros.text2)),
      );
}
