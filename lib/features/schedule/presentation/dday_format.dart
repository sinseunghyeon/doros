import '../../../ui.dart';
import '../domain/dday_entry.dart';

/// 일정이 언제인지: 기간이면 "12/5 – 12/9", 하루짜리면 "11월 27일 금요일"
String ddayWhenText(DdayEntry e, {bool withYear = false}) =>
    e.isPeriod ? e.periodText : koreanDate(e.date, withYear: withYear);

/// 목록 보조 줄: "12/5 – 12/9 · 대한민국 · 위젯에 표시 중" (나라가 없으면 빼고, [extra] 는 뒤에 붙인다)
String ddayCaption(DdayEntry e,
        {bool withYear = false, List<String> extra = const []}) =>
    [
      ddayWhenText(e, withYear: withYear),
      if (e.shownCountry.isNotEmpty) e.shownCountry,
      ...extra,
    ].join(' · ');
