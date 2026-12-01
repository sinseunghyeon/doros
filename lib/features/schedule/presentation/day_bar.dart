import 'package:flutter/material.dart';

import '../../../app/theme/doros_theme.dart';
import '../domain/watch_schedule.dart';

/// 선박 시간 하루 막대 (build6 `.day` + `.dayleg`). 높이 36 · 모서리 8 · 바탕 surface-dim.
/// 당직 구간 = text 색 바탕 + '당직'(bg 색), 나머지 = '휴식'(text-2). 11/600.
/// 지금: 2px accent 선(위아래 3 더 길고, 머리 8px). 아래 00 04 … 24 (11 text-3, 위 6).
class DayBar extends StatelessWidget {
  const DayBar({
    super.key,
    required this.schedules,
    required this.nowMs,
    required this.shipOffsetMinutes,
    this.height = 36,
  });

  final List<WatchSchedule> schedules;
  final int nowMs;
  final int shipOffsetMinutes;
  final double height;

  /// 하루를 당직/휴식 구간으로 나눈다 (분, 겹치면 합친다)
  static List<(int, int, bool)> segments(List<WatchSchedule> schedules) {
    final on = List<bool>.filled(kMinutesPerDay, false);
    final shown = schedules.any((s) => s.enabled)
        ? schedules.where((s) => s.enabled)
        : schedules;
    for (final s in shown) {
      for (final b in s.blocks) {
        for (var m = 0; m < b.durationMinutes; m++) {
          on[(b.startMinute + m) % kMinutesPerDay] = true;
        }
      }
    }
    final out = <(int, int, bool)>[];
    var start = 0;
    for (var m = 1; m <= kMinutesPerDay; m++) {
      if (m == kMinutesPerDay || on[m] != on[start]) {
        out.add((start, m, on[start]));
        start = m;
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final shipMinute = ((nowMs ~/ 60000 + shipOffsetMinutes) % kMinutesPerDay +
            kMinutesPerDay) %
        kMinutesPerDay;
    final enabled = schedules.any((s) => s.enabled);
    final segs = segments(schedules);
    final label = DorosType.caption.copyWith(
        fontSize: 11,
        height: 14 / 11,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.11);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: height,
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth;
          double x(int m) => w * m / kMinutesPerDay;
          return Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  color: c.surfaceDim,
                  child: Stack(children: [
                    for (final (a, b, watch) in segs)
                      Positioned(
                        left: x(a),
                        width: x(b) - x(a),
                        top: 0,
                        bottom: 0,
                        child: Container(
                          color:
                              watch ? (enabled ? c.text : c.lineStrong) : null,
                          alignment: Alignment.center,
                          child: x(b) - x(a) >= 26
                              ? Text(watch ? '당직' : '휴식',
                                  maxLines: 1,
                                  style: label.copyWith(
                                      color: watch ? c.bg : c.text2))
                              : null,
                        ),
                      ),
                  ]),
                ),
              ),
            ),
            Positioned(
              left: x(shipMinute) - 1,
              width: 2,
              top: -3,
              bottom: -3,
              child: Container(
                decoration: BoxDecoration(
                    color: c.accent, borderRadius: BorderRadius.circular(1)),
              ),
            ),
            Positioned(
              left: x(shipMinute) - 4,
              top: -4,
              child: Container(
                width: 8,
                height: 8,
                decoration:
                    BoxDecoration(color: c.accent, shape: BoxShape.circle),
              ),
            ),
          ]);
        }),
      ),
      const SizedBox(height: 6),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (final h in const ['00', '04', '08', '12', '16', '20', '24'])
          Text(h,
              style: DorosType.caption.copyWith(
                  fontSize: 11,
                  height: 14 / 11,
                  color: c.text3,
                  fontFeatures: DorosType.tnum)),
      ]),
    ]);
  }
}
