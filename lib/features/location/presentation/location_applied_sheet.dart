import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../app/theme/doros_theme.dart';
import '../../../core/time/zones.dart';
import '../../../core/ui/doros_sheet.dart';
import '../../../core/ui/doros_widgets.dart';
import '../../../ui.dart';
import '../../device_tz/presentation/manual_guide_screen.dart';

/// 위치 추천을 적용한 뒤 시간 화면 위에 띄우는 확인 시트.
///
/// - 기기 시계도 선박 시간대와 같음 → `applied` (가운데 정렬, 지인용 APK 가 바로 맞춘 경우)
/// - 기기 시계는 그대로 (스토어판·iOS) → sheet-4b: 직접 바꾸는 방법 안내
/// - crew 인데 아직 못 맞춤(대기·실패) → 시트 없이 시간 화면 상태 줄이 알려 준다
Future<void> showLocationAppliedSheet(
    BuildContext context, WidgetRef ref) async {
  final s = ref.read(shipStateProvider).snapshot;
  if (s == null) return;
  final caps = ref.read(capabilitiesProvider);
  final nowUtc = DateTime.fromMillisecondsSinceEpoch(ref.read(nowMsProvider)(),
      isUtc: true);
  final time =
      fmtTime(nowUtc.add(Duration(minutes: s.offsetMinutes)), sec: false);
  final label = offsetLabel(s.offsetMinutes);
  if (s.systemMatches) {
    await DorosSheet.show<void>(context,
        builder: (_) => LocationAppliedSheet(label: label, time: time));
    return;
  }
  if (caps.deviceTzControl) return;
  await DorosSheet.show<void>(context,
      builder: (c) => DorosSheet(
            mascot: true,
            title: '${withRo(label)} 맞췄어요',
            body:
                '선박 시간이 $time${hasBatchim(time) ? '이' : '가'} 됐어요. 기기 시계는 그대로라서 설정에서 직접 바꿔야 해요.',
            primaryLabel: '확인',
            onPrimary: () => Navigator.pop(c),
            secondaryLabel: '기기 시간대 바꾸는 방법',
            onSecondary: () {
              Navigator.pop(c);
              Navigator.of(context, rootNavigator: true)
                  .push(ManualGuideScreen.route());
            },
          ));
}

/// 목업 `applied`: 가운데 정렬 · 12 24 28 · 손잡이 아래 24 · 마스코트 88 (아래 16)
/// · 제목 (아래 8) · 본문 가운데 (아래 28) · 확인 48
class LocationAppliedSheet extends StatelessWidget {
  const LocationAppliedSheet(
      {super.key, required this.label, required this.time});
  final String label;
  final String time;

  @override
  Widget build(BuildContext context) {
    final c = context.doros;
    final safe = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          DorosSpace.margin, 12, DorosSpace.margin, safe > 28 ? safe : 28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 32,
          height: 4,
          decoration: BoxDecoration(
              color: c.lineStrong, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(height: 24),
        const DorosMascot(size: 88),
        const SizedBox(height: 16),
        Text('${withRo(label)} 맞췄어요',
            textAlign: TextAlign.center,
            style: DorosType.title.copyWith(color: c.text)),
        const SizedBox(height: 8),
        Text('기기 시계도 ${withIeyo(time)}.\nUTC 기준 시각은 바뀌지 않아요.',
            textAlign: TextAlign.center,
            style: DorosType.body
                .copyWith(color: c.text2, fontFeatures: DorosType.tnum)),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: DorosButton('확인',
              key: const ValueKey('sheet-primary'),
              onPressed: () => Navigator.pop(context)),
        ),
      ]),
    );
  }
}
