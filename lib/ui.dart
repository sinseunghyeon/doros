import 'dart:async';

import 'package:flutter/widgets.dart';

// 공통 포맷 유틸. (색상은 app_colors.dart 의 AppColors 에서 관리)

String fmtTime(DateTime t, {bool sec = true}) {
  String two(int n) => n.toString().padLeft(2, '0');
  return sec
      ? '${two(t.hour)}:${two(t.minute)}:${two(t.second)}'
      : '${two(t.hour)}:${two(t.minute)}';
}

/// 분 단위 오프셋 → "UTC+9" / "UTC+9:30"
String offLabel(int minutes) {
  final sign = minutes >= 0 ? '+' : '-';
  final m = minutes.abs();
  return m % 60 == 0
      ? 'UTC$sign${m ~/ 60}'
      : 'UTC$sign${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
}

/// 1초마다 [builder] 만 다시 그린다 (페이지 전체 리빌드 없음). 화면이 사라지면 타이머도 멈춘다.
class ClockTicker extends StatefulWidget {
  const ClockTicker({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  State<ClockTicker> createState() => _ClockTickerState();
}

class _ClockTickerState extends State<ClockTicker> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
