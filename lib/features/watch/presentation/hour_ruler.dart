import 'package:flutter/material.dart';

import '../../../app/theme/doros_theme.dart';

/// 눈금자 (build `.ruler`): 선박 / UTC / 기기 3줄 × 7시간 칸, 지금 칸은 왼쪽에서 4번째.
/// 줄 높이 30 · 줄 사이 2 · 라벨 52 (12/500 text-2) · 칸 13 text-3, 왼쪽 1px line, 모서리 6.
/// 밤(19–06시) 칸은 night, 지금 칸 text 600. 기기 줄이 선박과 다르면 [deviceWarn] 일 때 warn.
/// 지금 선: 2px accent, 위아래 6 더 길고 머리 8px.
class HourRuler extends StatelessWidget {
  const HourRuler({
    super.key,
    required this.nowUtc,
    required this.shipOffsetMinutes,
    required this.deviceOffsetMinutes,
    this.deviceWarn = false,
  });

  final DateTime nowUtc;
  final int shipOffsetMinutes;
  final int deviceOffsetMinutes;
  final bool deviceWarn;

  static const _labelWidth = 52.0;
  static const _rowHeight = 30.0;
  static const _cells = 7;
  static const _nowIndex = 3;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final ship = nowUtc.add(Duration(minutes: shipOffsetMinutes));
    // 지금 칸 = 선박 시간 지금 시(時)의 시작
    final colStart = DateTime.utc(
            nowUtc.year, nowUtc.month, nowUtc.day, nowUtc.hour, nowUtc.minute)
        .subtract(Duration(minutes: ship.minute));
    final frac = (ship.minute + ship.second / 60) / 60;
    final mismatch = deviceOffsetMinutes != shipOffsetMinutes;
    String two(int v) => v.toString().padLeft(2, '0');

    Widget row(String label, int offset, {bool warn = false}) {
      return SizedBox(
        height: _rowHeight,
        child: Row(children: [
          SizedBox(
            width: _labelWidth,
            child: Text(label,
                style: DorosType.caption.copyWith(
                    color: warn ? c.warn : c.text2,
                    fontWeight: warn ? FontWeight.w600 : FontWeight.w500)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Row(children: [
                for (var k = 0; k < _cells; k++)
                  Expanded(
                    child: Builder(builder: (_) {
                      final t = colStart
                          .add(Duration(hours: k - _nowIndex, minutes: offset));
                      final night = t.hour >= 19 || t.hour < 6;
                      final isNow = k == _nowIndex;
                      final text = t.minute == 0
                          ? two(t.hour)
                          : '${t.hour}:${two(t.minute)}';
                      return Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: night ? c.nightShade : null,
                          border: k == 0
                              ? null
                              : Border(
                                  left: BorderSide(color: c.line, width: 1)),
                        ),
                        child: Text(
                          text,
                          maxLines: 1,
                          style: DorosType.label.copyWith(
                            fontFeatures: DorosType.tnum,
                            fontWeight:
                                isNow ? FontWeight.w600 : FontWeight.w400,
                            color: isNow ? (warn ? c.warn : c.text) : c.text3,
                          ),
                        ),
                      );
                    }),
                  ),
              ]),
            ),
          ),
        ]),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: LayoutBuilder(builder: (context, box) {
        final cellW = (box.maxWidth - _labelWidth) / _cells;
        final x = _labelWidth + cellW * (_nowIndex + frac);
        return Stack(clipBehavior: Clip.none, children: [
          Column(children: [
            row('선박', shipOffsetMinutes),
            const SizedBox(height: 2),
            row('UTC', 0),
            const SizedBox(height: 2),
            row('기기', deviceOffsetMinutes, warn: mismatch && deviceWarn),
          ]),
          Positioned(
            left: x - 1,
            top: -6,
            bottom: -6,
            child: IgnorePointer(
              child: Container(
                width: 2,
                decoration: BoxDecoration(
                    color: c.accent, borderRadius: BorderRadius.circular(1)),
              ),
            ),
          ),
          Positioned(
            left: x - 4,
            top: -9,
            child: IgnorePointer(
              child: Container(
                width: 8,
                height: 8,
                decoration:
                    BoxDecoration(color: c.accent, shape: BoxShape.circle),
              ),
            ),
          ),
        ]);
      }),
    );
  }
}
