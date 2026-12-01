import 'dart:async';

import 'package:flutter/widgets.dart';

// 공통 포맷 유틸. (색상·글자는 app/theme/doros_theme.dart)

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

/// 마지막 글자에 받침이 있는지 (한글 음절·숫자 읽기 기준). 조사 고르기용.
bool hasBatchim(String word) {
  final t = word.trim();
  if (t.isEmpty) return false;
  final ch = t.codeUnitAt(t.length - 1);
  if (ch >= 0xAC00 && ch <= 0xD7A3) return (ch - 0xAC00) % 28 != 0;
  // 숫자: 영·일·삼·육·칠·팔(받침) / 이·사·오·구(없음)
  const digitBatchim = {0x30, 0x31, 0x33, 0x36, 0x37, 0x38};
  if (ch >= 0x30 && ch <= 0x39) return digitBatchim.contains(ch);
  return false;
}

/// "서울과" / "싱가포르와"
String withGwa(String word) => '$word${hasBatchim(word) ? '과' : '와'}';

/// "UTC+8이에요" / "UTC+9예요"
String withIeyo(String word) => '$word${hasBatchim(word) ? '이에요' : '예요'}';

/// "UTC+1:30은" / "UTC+9는"
String withEun(String word) => '$word${hasBatchim(word) ? '은' : '는'}';

/// "UTC+9로" / "UTC+1:30으로" (ㄹ 받침은 "로")
String withRo(String word) {
  final t = word.trim();
  if (t.isEmpty) return word;
  final ch = t.codeUnitAt(t.length - 1);
  final rieul = ch >= 0xAC00 && ch <= 0xD7A3 && (ch - 0xAC00) % 28 == 8;
  final digitRieul = ch == 0x31 || ch == 0x37 || ch == 0x38; // 일·칠·팔
  return '$word${!hasBatchim(word) || rieul || digitRieul ? '로' : '으로'}';
}

const _weekdaysKo = ['월', '화', '수', '목', '금', '토', '일'];

/// 'yyyy-MM-dd' → "11월 27일 금요일" ([withYear] 면 "2026년 11월 27일 금요일"). 형식이 틀리면 그대로.
String koreanDate(String ymd, {bool withYear = false}) {
  final d = DateTime.tryParse(ymd);
  if (d == null) return ymd;
  return koreanDateOf(d, withYear: withYear);
}

/// 날짜(시각 무시) → "11월 27일 금요일"
String koreanDateOf(DateTime d, {bool withYear = false}) =>
    '${withYear ? '${d.year}년 ' : ''}${d.month}월 ${d.day}일 ${_weekdaysKo[d.weekday - 1]}요일';
