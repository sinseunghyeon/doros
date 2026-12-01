import 'zones.dart';

/// 일광 절약 시간(DST)이 없는 대표 도시 한 곳.
/// store·iOS 에서 "설정 › 날짜 및 시간 › 시간대" 로 직접 고를 도시를 안내할 때 쓴다.
/// 순수 Dart — Flutter·Riverpod 을 쓰지 않는다.
final class DstFreeCity {
  const DstFreeCity({
    required this.offsetMinutes,
    required this.ianaZone,
    required this.nameKo,
    required this.nameEn,
    required this.countryKo,
    this.alsoKo = const [],
    this.alsoZones = const [],
    this.pickableInSettings = true,
  });

  /// UTC 오프셋 (분, 연중 고정)
  final OffsetMinutes offsetMinutes;

  /// 대표 IANA 시간대 (DST 없음, tzdata 2026 확인)
  final String ianaZone;

  /// 설정 앱 목록에서 찾을 이름
  final String nameKo;
  final String nameEn;

  /// 국가·지역 (설정 앱이 나라 → 도시 순서로 고르게 할 때)
  final String countryKo;

  /// 같은 시각을 쓰는 다른 DST 없는 도시 (안내 화면에 병기)
  final List<String> alsoKo;

  /// [alsoKo] 의 IANA 시간대 (테스트에서 DST 가 없는지 같이 검사)
  final List<String> alsoZones;

  /// 휴대전화 설정 앱의 시간대 목록에서 고를 수 있는 도시인지.
  /// UTC−12 처럼 사람이 사는 도시가 없으면 false (앱·위젯에만 표시).
  final bool pickableInSettings;

  /// "UTC+9"
  String get offsetText => offsetLabel(offsetMinutes);
}

/// 지원하는 모든 오프셋 (UTC−12 ~ UTC+14, 30분 단위) 중 실제로 쓰이는 시간대 → DST 없는 대표 도시.
///
/// - 정시 27개는 모두 있다 (UTC−12 는 무인도라 [DstFreeCity.pickableInSettings] = false).
/// - 30분 값은 실제 고정 시간대가 있는 6개(−9:30, +3:30, +4:30, +5:30, +6:30, +9:30)만 있다.
///   나머지 30분 값(예: UTC+1:30)은 세계 어디에서도 쓰지 않아 기기 시계를 맞출 도시가 없다.
/// - 모든 도시·병기 도시는 tzdata 2026f 로 2024~2028년 매주 오프셋이 같은지(DST 없음) 확인했다.
///   Dart 쪽은 `test/core/dst_free_cities_test.dart` 가 `timezone` 패키지로 다시 확인한다.
/// - 일부러 뺀 곳: 카이로(2023년 DST 재도입), 피지(DST 중단은 임시), 뉴펀들랜드(−3:30, DST 있음),
///   로드하우섬(+10:30, 30분 DST). 테헤란은 2022년에 DST 를 폐지해서 넣었다.
const List<DstFreeCity> kDstFreeCities = [
  DstFreeCity(
      offsetMinutes: -720,
      ianaZone: 'Etc/GMT+12',
      nameKo: '베이커섬',
      nameEn: 'Baker Island',
      countryKo: '미국령 군소 제도 (무인도)',
      pickableInSettings: false),
  DstFreeCity(
      offsetMinutes: -660,
      ianaZone: 'Pacific/Pago_Pago',
      nameKo: '파고파고',
      nameEn: 'Pago Pago',
      countryKo: '아메리칸사모아',
      alsoKo: ['니우에'],
      alsoZones: ['Pacific/Niue']),
  DstFreeCity(
      offsetMinutes: -600,
      ianaZone: 'Pacific/Honolulu',
      nameKo: '호놀룰루',
      nameEn: 'Honolulu',
      countryKo: '미국 하와이',
      alsoKo: ['타히티', '라로통가'],
      alsoZones: ['Pacific/Tahiti', 'Pacific/Rarotonga']),
  DstFreeCity(
      offsetMinutes: -570,
      ianaZone: 'Pacific/Marquesas',
      nameKo: '마르키즈 제도',
      nameEn: 'Marquesas Islands',
      countryKo: '프랑스령 폴리네시아'),
  DstFreeCity(
      offsetMinutes: -540,
      ianaZone: 'Pacific/Gambier',
      nameKo: '감비에 제도',
      nameEn: 'Gambier Islands',
      countryKo: '프랑스령 폴리네시아'),
  DstFreeCity(
      offsetMinutes: -480,
      ianaZone: 'Pacific/Pitcairn',
      nameKo: '핏케언 제도',
      nameEn: 'Pitcairn Islands',
      countryKo: '영국령 핏케언'),
  DstFreeCity(
      offsetMinutes: -420,
      ianaZone: 'America/Phoenix',
      nameKo: '피닉스',
      nameEn: 'Phoenix',
      countryKo: '미국 애리조나',
      alsoKo: ['에르모시요'],
      alsoZones: ['America/Hermosillo']),
  DstFreeCity(
      offsetMinutes: -360,
      ianaZone: 'America/Guatemala',
      nameKo: '과테말라시티',
      nameEn: 'Guatemala City',
      countryKo: '과테말라',
      alsoKo: [
        '산살바도르',
        '산호세(코스타리카)',
        '리자이나'
      ],
      alsoZones: [
        'America/El_Salvador',
        'America/Costa_Rica',
        'America/Regina'
      ]),
  DstFreeCity(
      offsetMinutes: -300,
      ianaZone: 'America/Bogota',
      nameKo: '보고타',
      nameEn: 'Bogotá',
      countryKo: '콜롬비아',
      alsoKo: ['리마', '파나마'],
      alsoZones: ['America/Lima', 'America/Panama']),
  DstFreeCity(
      offsetMinutes: -240,
      ianaZone: 'America/Caracas',
      nameKo: '카라카스',
      nameEn: 'Caracas',
      countryKo: '베네수엘라',
      alsoKo: ['라파스', '산토도밍고'],
      alsoZones: ['America/La_Paz', 'America/Santo_Domingo']),
  DstFreeCity(
      offsetMinutes: -180,
      ianaZone: 'America/Argentina/Buenos_Aires',
      nameKo: '부에노스아이레스',
      nameEn: 'Buenos Aires',
      countryKo: '아르헨티나',
      alsoKo: ['상파울루', '몬테비데오'],
      alsoZones: ['America/Sao_Paulo', 'America/Montevideo']),
  DstFreeCity(
      offsetMinutes: -120,
      ianaZone: 'America/Noronha',
      nameKo: '페르난두지노로냐',
      nameEn: 'Fernando de Noronha',
      countryKo: '브라질',
      alsoKo: ['사우스조지아'],
      alsoZones: ['Atlantic/South_Georgia']),
  DstFreeCity(
      offsetMinutes: -60,
      ianaZone: 'Atlantic/Cape_Verde',
      nameKo: '프라이아',
      nameEn: 'Praia',
      countryKo: '카보베르데'),
  DstFreeCity(
      offsetMinutes: 0,
      ianaZone: 'Atlantic/Reykjavik',
      nameKo: '레이캬비크',
      nameEn: 'Reykjavík',
      countryKo: '아이슬란드',
      alsoKo: ['아크라', '다카르'],
      alsoZones: ['Africa/Accra', 'Africa/Dakar']),
  DstFreeCity(
      offsetMinutes: 60,
      ianaZone: 'Africa/Lagos',
      nameKo: '라고스',
      nameEn: 'Lagos',
      countryKo: '나이지리아',
      alsoKo: ['알제', '튀니스'],
      alsoZones: ['Africa/Algiers', 'Africa/Tunis']),
  DstFreeCity(
      offsetMinutes: 120,
      ianaZone: 'Africa/Johannesburg',
      nameKo: '요하네스버그',
      nameEn: 'Johannesburg',
      countryKo: '남아프리카공화국',
      alsoKo: ['마푸투'],
      alsoZones: ['Africa/Maputo']),
  DstFreeCity(
      offsetMinutes: 180,
      ianaZone: 'Asia/Riyadh',
      nameKo: '리야드',
      nameEn: 'Riyadh',
      countryKo: '사우디아라비아',
      alsoKo: ['모스크바', '나이로비', '이스탄불'],
      alsoZones: ['Europe/Moscow', 'Africa/Nairobi', 'Europe/Istanbul']),
  DstFreeCity(
      offsetMinutes: 210,
      ianaZone: 'Asia/Tehran',
      nameKo: '테헤란',
      nameEn: 'Tehran',
      countryKo: '이란'),
  DstFreeCity(
      offsetMinutes: 240,
      ianaZone: 'Asia/Dubai',
      nameKo: '두바이',
      nameEn: 'Dubai',
      countryKo: '아랍에미리트',
      alsoKo: ['무스카트', '바쿠'],
      alsoZones: ['Asia/Muscat', 'Asia/Baku']),
  DstFreeCity(
      offsetMinutes: 270,
      ianaZone: 'Asia/Kabul',
      nameKo: '카불',
      nameEn: 'Kabul',
      countryKo: '아프가니스탄'),
  DstFreeCity(
      offsetMinutes: 300,
      ianaZone: 'Asia/Karachi',
      nameKo: '카라치',
      nameEn: 'Karachi',
      countryKo: '파키스탄',
      alsoKo: ['타슈켄트', '몰디브'],
      alsoZones: ['Asia/Tashkent', 'Indian/Maldives']),
  DstFreeCity(
      offsetMinutes: 330,
      ianaZone: 'Asia/Kolkata',
      nameKo: '콜카타',
      nameEn: 'Kolkata',
      countryKo: '인도',
      alsoKo: ['콜롬보'],
      alsoZones: ['Asia/Colombo']),
  DstFreeCity(
      offsetMinutes: 360,
      ianaZone: 'Asia/Dhaka',
      nameKo: '다카',
      nameEn: 'Dhaka',
      countryKo: '방글라데시',
      alsoKo: ['비슈케크'],
      alsoZones: ['Asia/Bishkek']),
  DstFreeCity(
      offsetMinutes: 390,
      ianaZone: 'Asia/Yangon',
      nameKo: '양곤',
      nameEn: 'Yangon',
      countryKo: '미얀마',
      alsoKo: ['코코스 제도'],
      alsoZones: ['Indian/Cocos']),
  DstFreeCity(
      offsetMinutes: 420,
      ianaZone: 'Asia/Bangkok',
      nameKo: '방콕',
      nameEn: 'Bangkok',
      countryKo: '태국',
      alsoKo: ['자카르타', '호찌민'],
      alsoZones: ['Asia/Jakarta', 'Asia/Ho_Chi_Minh']),
  DstFreeCity(
      offsetMinutes: 480,
      ianaZone: 'Asia/Singapore',
      nameKo: '싱가포르',
      nameEn: 'Singapore',
      countryKo: '싱가포르',
      alsoKo: [
        '홍콩',
        '상하이',
        '마닐라',
        '퍼스'
      ],
      alsoZones: [
        'Asia/Hong_Kong',
        'Asia/Shanghai',
        'Asia/Manila',
        'Australia/Perth'
      ]),
  DstFreeCity(
      offsetMinutes: 540,
      ianaZone: 'Asia/Seoul',
      nameKo: '서울',
      nameEn: 'Seoul',
      countryKo: '대한민국',
      alsoKo: ['도쿄', '야쿠츠크'],
      alsoZones: ['Asia/Tokyo', 'Asia/Yakutsk']),
  DstFreeCity(
      offsetMinutes: 570,
      ianaZone: 'Australia/Darwin',
      nameKo: '다윈',
      nameEn: 'Darwin',
      countryKo: '오스트레일리아 노던준주'),
  DstFreeCity(
      offsetMinutes: 600,
      ianaZone: 'Australia/Brisbane',
      nameKo: '브리즈번',
      nameEn: 'Brisbane',
      countryKo: '오스트레일리아 퀸즐랜드',
      alsoKo: ['괌', '포트모르즈비'],
      alsoZones: ['Pacific/Guam', 'Pacific/Port_Moresby']),
  DstFreeCity(
      offsetMinutes: 660,
      ianaZone: 'Pacific/Noumea',
      nameKo: '누메아',
      nameEn: 'Nouméa',
      countryKo: '뉴칼레도니아',
      alsoKo: ['호니아라'],
      alsoZones: ['Pacific/Guadalcanal']),
  DstFreeCity(
      offsetMinutes: 720,
      ianaZone: 'Pacific/Majuro',
      nameKo: '마주로',
      nameEn: 'Majuro',
      countryKo: '마셜 제도',
      alsoKo: ['타라와'],
      alsoZones: ['Pacific/Tarawa']),
  DstFreeCity(
      offsetMinutes: 780,
      ianaZone: 'Pacific/Tongatapu',
      nameKo: '누쿠알로파',
      nameEn: 'Nukuʻalofa',
      countryKo: '통가',
      alsoKo: ['아피아'],
      alsoZones: ['Pacific/Apia']),
  DstFreeCity(
      offsetMinutes: 840,
      ianaZone: 'Pacific/Kiritimati',
      nameKo: '키리티마티',
      nameEn: 'Kiritimati',
      countryKo: '키리바시'),
];

final Map<OffsetMinutes, DstFreeCity> _byOffset = {
  for (final c in kDstFreeCities) c.offsetMinutes: c,
};

/// 오프셋 → DST 없는 대표 도시. 세계에서 쓰지 않는 30분 값(예: UTC+1:30)은 null.
DstFreeCity? dstFreeCityFor(OffsetMinutes minutes) =>
    _byOffset[clampOffset(minutes)];

/// 지원 범위의 모든 오프셋 (UTC−12 ~ UTC+14, 30분 단위, 55개)
List<OffsetMinutes> allSupportedOffsets() => [
      for (var o = kMinOffsetMinutes;
          o <= kMaxOffsetMinutes;
          o += kOffsetStepMinutes)
        o,
    ];
