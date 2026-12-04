import '../../../core/time/zones.dart';

/// 안내 단계 한 줄 (제목 + 선택 보조 줄)
final class GuideStep {
  const GuideStep(this.title, [this.sub]);
  final String title;
  final String? sub;
}

/// store·iOS: 사용자가 휴대전화 설정에서 시간대를 직접 바꾸는 안내 (목업 `ios-manual-guide`, `android-manual-guide`).
/// 순수 Dart — 문구와 단계만 만든다.
final class ManualGuide {
  const ManualGuide({
    required this.offsetMinutes,
    required this.city,
    required this.cityCaption,
    required this.steps,
    required this.notes,
    required this.buttonLabel,
    required this.footnote,
  });

  final OffsetMinutes offsetMinutes;

  /// 설정에서 고를 DST 없는 도시. 고를 도시가 없으면 null (앱·위젯에만 표시)
  final DstFreeCity? city;

  /// 도시 이름 아래 한 줄 (iOS: 같은 시간 도시 · 서머타임 없음 / Android: 목록 표기)
  final String cityCaption;
  final List<GuideStep> steps;

  /// 아래 안내 (Android: 기기마다 메뉴가 달라요). 마지막에 '돌아오면 확인' 줄은 화면이 붙인다.
  final List<String> notes;
  final String buttonLabel;
  final String footnote;

  String get offsetText => offsetLabel(offsetMinutes);
}

/// "GMT+09:00"
String gmtLabel(OffsetMinutes m) {
  final sign = m < 0 ? '-' : '+';
  final a = m.abs();
  String two(int v) => v.toString().padLeft(2, '0');
  return 'GMT$sign${two(a ~/ 60)}:${two(a % 60)}';
}

/// [isIos] 면 iPhone 설정 경로, 아니면 Android(삼성 경로 병기)
ManualGuide buildManualGuide(OffsetMinutes offset, {required bool isIos}) {
  final found = dstFreeCityFor(offset);
  final city = found != null && found.pickableInSettings ? found : null;
  final label = offsetLabel(offset);
  if (city == null) {
    return ManualGuide(
      offsetMinutes: offset,
      city: null,
      cityCaption: '설정에서 고를 수 있는 도시가 없어요',
      steps: [
        GuideStep('$label 시간대를 쓰는 도시가 없어요', '휴대전화 설정에서 고를 수 없어요'),
        GuideStep('앱과 위젯은 선박 시간($label)으로 보여요'),
        const GuideStep('가까운 정시 시간대를 쓰려면', '선박 시간을 30분 바꿔 보세요'),
      ],
      notes: const [],
      buttonLabel: isIos ? '' : '날짜 및 시간 설정 열기',
      footnote: '',
    );
  }
  if (isIos) {
    final same =
        city.alsoKo.isEmpty ? '' : '같은 시간: ${city.alsoKo.join(', ')} · ';
    return ManualGuide(
      offsetMinutes: offset,
      city: city,
      cityCaption: '$same서머타임 없음',
      steps: [
        const GuideStep('설정 › 일반 › 날짜 및 시간'),
        const GuideStep('‘자동으로 설정’ 끄기', '켜져 있으면 통신사 시간대로 돌아가요'),
        GuideStep('‘시간대’에서 ‘${city.nameKo}’ 검색해서 고르기'),
      ],
      notes: const [],
      buttonLabel: '',
      // iOS 공개 API 로는 도로스 앱 설정까지만 열려서 버튼을 두지 않는다.
      footnote: 'iOS에서는 앱이 날짜 및 시간 화면을 열 수 없어요. 설정 앱을 직접 열어 위 순서대로 바꿔 주세요',
    );
  }
  return ManualGuide(
    offsetMinutes: offset,
    city: city,
    cityCaption:
        '목록에 따라 ‘${city.countryKo} 표준시’ 또는 ‘${gmtLabel(offset)} ${city.nameKo}’로 보여요',
    steps: [
      const GuideStep('설정 › 시스템 › 날짜 및 시간', '삼성: 설정 › 일반 › 날짜 및 시간'),
      const GuideStep('‘자동 시간대’ 끄기', '‘위치를 사용하여 시간대 설정’이 있으면 그것도 끄기'),
      GuideStep('‘시간대’ › 지역 ‘${city.countryKo}’ › ‘${city.nameKo}’'),
    ],
    notes: const ['기기마다 메뉴 이름과 경로가 조금씩 달라요. 안 보이면 설정 검색창에 ‘시간대’를 입력해 보세요.'],
    buttonLabel: '날짜 및 시간 설정 열기',
    footnote: '휴대전화의 ‘날짜 및 시간’ 화면이 바로 열려요',
  );
}
